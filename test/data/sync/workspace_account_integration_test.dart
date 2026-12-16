import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/config/app_env.dart';
import 'package:plantree/core/platform/sync_profile_store.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/local/planning_scope.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/account_session_manager.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/repositories/planning_account_controller.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/sync_engine.dart';
import 'package:uuid/uuid.dart';

class _Vault implements SyncCredentialVault {
  final Map<String, String> _tokens = <String, String>{};

  @override
  Future<String?> read(String key) async => _tokens[key];

  @override
  Future<void> write(String key, String? token) async {
    if (token == null) {
      _tokens.remove(key);
    } else {
      _tokens[key] = token;
    }
  }
}

class _Device {
  _Device(this.root);
  final Directory root;
  final env = AppEnvironment.resolve(
    isReleaseBuild: false,
    configuredEnvironment: 'dev',
  );
  final vault = _Vault();
  late AccountSessionManager manager;
  late AccountWorkspace offline;
  late AccountWorkspace active;
  late SyncProfileStore store;

  AppDatabase open(String name) =>
      AppDatabase(NativeDatabase(File('${root.path}/$name.sqlite')));

  Future<void> init() async {
    store = SyncProfileStore(
      metadata: File('${root.path}/profile.json'),
      environment: env,
      vault: vault,
    );
    offline = await AccountWorkspace.local(open('offline'));
    addTearDown(offline.database.close);
    await start();
  }

  Future<void> start() async {
    manager = AccountSessionManager(
      environment: env,
      store: store,
      offline: offline,
      openDatabase: open,
      onWorkspace: (next) async => active = next,
    );
    addTearDown(manager.close);
    active = await manager.initialize();
  }

  Future<void> sync() async {
    await manager.setNetworkActive(true);
    await manager.syncNow();
    final status = manager.state.sync;
    expect(status.phase, SyncPhase.synced, reason: status.error);
    await manager.setNetworkActive(false);
  }

  Future<void> confirm(
    PlanningReview review, {
    bool backup = true,
    bool synced = true,
  }) => manager.planning.confirmPlanning(
    review,
    backupConfirmed: backup,
    devicesSynced: synced,
  );
}

Matcher _code(String code) =>
    isA<SyncRemoteException>().having((e) => e.code, 'code', code);

void main() {
  final server = Platform.environment['PLANTREE_TEST_SERVER'];
  final legacy = Platform.environment['PLANTREE_TEST_LEGACY_SERVER'];
  const uuid = Uuid();
  const day = CreateTaskInput(
    title: '旧版任务',
    granularity: Granularity.day,
    periodKey: '2026-12-01',
  );

  Future<_Device> newDevice() async {
    final root = await Directory.systemTemp.createTemp('plantree_p5_device_');
    addTearDown(() => root.delete(recursive: true));
    final device = _Device(root);
    await device.init();
    return device;
  }

  setUp(() {
    final previous = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = previous,
    );
  });

  test('offline calendar journals from first write and a V2 import cannot truncate it', () async {
    final d = await newDevice();
    expect(await d.manager.planning.hasOfflinePlanningContent(), isFalse);
    final task = await d.offline.tasks.createTask(day);
    expect(
      (await d.offline.planning!.loadHistory(task.id)).events.single.action,
      'create',
    );
    expect(await d.manager.planning.hasOfflinePlanningContent(), isTrue);
    await expectLater(
      d.manager.connect(
        server: Uri.parse('http://127.0.0.1:1'),
        username: 'someone',
        password: 'testpass1234',
        register: false,
        importChoice: OfflineImportChoice.merge,
      ),
      throwsA(_code('planning_import_unsupported')),
    );
    expect((await d.offline.planning!.exportBackup())['format_version'], 2);
    expect(d.active, same(d.offline));
  });

  test('legacy service still syncs task-only copies and cannot enable the new protocol', () async {
    final d = await newDevice();
    final oldDb = AppDatabase(NativeDatabase.memory());
    addTearDown(oldDb.close);
    final old = LocalTaskRepository(oldDb);
    await old.createTask(day);
    await d.offline.planning!.restore(await old.exportBackupPayload());
    expect(await d.manager.planning.hasOfflinePlanningContent(), isFalse);
    await d.manager.close();
    var saved = false;
    d.manager = AccountSessionManager(
      environment: d.env,
      store: d.store,
      offline: d.offline,
      openDatabase: d.open,
      writeImportBackup: (payload) async =>
          saved = payload['format_version'] == 1,
      onWorkspace: (next) async => d.active = next,
    );
    addTearDown(d.manager.close);
    await d.manager.initialize();
    await d.manager.connect(
      server: Uri.parse(legacy!),
      username: 'p5_${uuid.v4().substring(0, 8)}',
      password: 'Test-${uuid.v4()}',
      register: true,
      importChoice: OfflineImportChoice.merge,
    );
    await d.sync();
    expect(saved, isTrue);
    expect((await d.active.tasks.getAllLive()).single.title, '旧版任务');
    await expectLater(
      d.manager.planning.inspectPlanning(),
      throwsA(_code('planning_unavailable')),
    );
    expect(d.active.planning, isNull);
    await d.sync();
  }, skip: legacy == null ? 'Needs legacy fixture' : false);

  test('two real account sessions: explicit upgrade, offline review, scoped restart and sync', () async {
    final a = await newDevice();
    final b = await newDevice();
    final name = 'p5_${uuid.v4().substring(0, 8)}';
    final password = 'Test-${uuid.v4()}';
    Future<void> login(_Device d, {bool register = false, String? user}) =>
        d.manager.connect(
          server: Uri.parse(server!),
          username: user ?? name,
          password: password,
          register: register,
          importChoice: OfflineImportChoice.accountOnly,
        );
    await login(a, register: true);
    final first = await a.active.tasks.createTask(day);
    await a.sync();
    await login(b);
    await b.sync();
    final old = await a.manager.planning.inspectPlanning();
    expect(old.transition, PlanningTransition.upgrade);
    expect(a.active.planning, isNull);
    await expectLater(
      a.confirm(old, backup: false),
      throwsA(_code('confirmation_required')),
    );
    await expectLater(
      a.confirm(old, synced: false),
      throwsA(_code('confirmation_required')),
    );
    await b.active.tasks.updateTask(
      UpdateTaskInput(taskId: first.id, title: '另一端修改'),
    );
    await b.sync();
    await expectLater(a.confirm(old), throwsA(_code('sync_cursor_changed')));
    await a.sync();
    final ready = await a.manager.planning.inspectPlanning();
    expect((await a.active.tasks.exportBackupPayload())['format_version'], 1);
    await b.active.tasks.updateTask(
      UpdateTaskInput(taskId: first.id, title: '保留的离线编辑'),
    );
    await a.confirm(ready);
    expect(a.manager.state.planningActive, isTrue);
    expect((await a.active.planning!.loadHistory(first.id)).events, isEmpty);
    final review = await b.manager.planning.inspectPlanning();
    expect(review.transition, PlanningTransition.review);
    await expectLater(
      b.confirm(review, backup: false),
      throwsA(_code('confirmation_required')),
    );
    expect(await b.active.backend!.pendingCount(), greaterThan(0));
    await b.confirm(review);
    expect(await b.manager.conflicts(), isEmpty);
    final draft = (await b.manager.planning.planningDrafts()).single;
    await b.manager.planning.resolvePlanningDraft(
      draft,
      apply: true,
      approvals: const [],
    );
    expect(await b.manager.planning.planningDrafts(), isEmpty);
    await b.sync();
    await a.sync();
    expect((await a.active.tasks.getById(first.id))!.title, '保留的离线编辑');

    final goal = await a.active.planning!.saveGoal(title: '双端目标');
    final task = await a.active.tasks.createTask(
      CreateTaskInput(
        title: '日期联动',
        granularity: Granularity.day,
        periodKey: '2026-12-31',
        goalId: goal.id,
      ),
    );
    await a.active.tasks.deferTask(
      taskId: task.id,
      targetPeriodKey: '2027-01-01',
    );
    await a.sync();
    await b.sync();
    final history = await b.active.planning!.loadHistory(task.id);
    expect(history.history.single.path, ['双端目标']);
    expect(history.tasks[task.id]!.periodKey, '2027-01-01');
    await b.manager.close();
    await b.start();
    expect(b.active.planning, isNotNull);
    expect(
      (await b.active.planning!.loadCurrent()).tasks[task.id]!.goalId,
      goal.id,
    );
    await expectLater(
      reopenPlanningAccount(b.active.database, 'wrong'),
      throwsA(isA<DomainValidationException>()),
    );
    await b.active.tasks.deferTask(
      taskId: task.id,
      targetPeriodKey: '2027-01-03',
    );
    await b.sync();
    await a.sync();
    expect(
      (await a.active.planning!.loadHistory(task.id)).history,
      hasLength(2),
    );
    expect((await a.active.planning!.exportBackup())['format_version'], 2);
    await a.manager.disconnect();
    expect(a.active, same(a.offline));
    expect((await a.active.planning!.loadCurrent()).tasks, isEmpty);
    await login(a, register: true, user: 'other_${uuid.v4().substring(0, 8)}');
    expect(a.active.planning, isNull);
    expect(await a.active.tasks.getAllLive(), isEmpty);
    await expectLater(a.confirm(ready), throwsA(_code('account_mismatch')));
    await a.manager.disconnect();
    await login(a);
    await a.sync();
    expect(
      (await a.active.planning!.loadHistory(task.id)).history,
      hasLength(2),
    );
  }, skip: server == null ? 'Needs isolated Go service' : false);
}
