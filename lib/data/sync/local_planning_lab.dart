import 'dart:async';

import 'package:drift/native.dart';

import '../../core/platform/http_sync_client.dart';
import '../../core/platform/planning_lab_host.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/planning_draft.dart';
import '../../domain/models/planning_snapshot.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/repositories/planning_lab.dart';
import '../../domain/repositories/sync_backend.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/backup_validator_service.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import '../repositories/local_planning_repository.dart';
import '../repositories/local_task_repository.dart';
import '../repositories/planning_drafts.dart';
import 'local_sync_backend.dart';
import 'planning_sync.dart';
import 'sync_pull_runner.dart';

class LocalPlanningLab implements PlanningLab {
  LocalPlanningLab(this.host)
    : _db = AppDatabase(NativeDatabase.createInBackground(host.database));
  final PlanningLabHost host;
  final AppDatabase _db;
  HttpSyncClient? _client;
  PlanningSync? _sync;
  SyncPosition? _backedUp;
  bool _closed = false;

  @override
  String get label => host.label;
  @override
  String? get backupPath => _backedUp == null ? null : host.backup.path;
  @override
  late final LocalPlanningRepository repository = LocalPlanningRepository(_db);
  late final _drafts = PlanningDrafts(_db);

  @override
  Stream<int> get localWrites => _db
      .customSelect(
        'SELECT coalesce(max(revision),0) AS last FROM sync_outbox',
        readsFrom: {
          _db.syncOutbox,
          _db.tasks,
          _db.longTermGoals,
          _db.appSettingsEntries,
        },
      )
      .watchSingle()
      .map((r) => r.read<int>('last'))
      .distinct()
      .where((revision) => revision > 0);

  @override
  Stream<int> get remoteHints => _client!.planning.subscribe();

  Future<PlanningSync> _login() async {
    if (_closed) throw StateError('closed');
    _client?.dispose();
    final http = _client = HttpSyncClient(
      serverUri: host.server,
      allowInsecureLocal: true,
    );
    final session = await http.login(
      username: 'planning_lab',
      password: host.password,
      deviceId: host.deviceId,
      deviceName: 'PlanTree P4 $label',
    );
    return _sync = PlanningSync(
      _db,
      http.planning,
      userId: session.user.id,
      deviceId: host.deviceId,
    );
  }

  @override
  Future<LabStage> connect({
    bool confirmedRestore = false,
    bool reviewLegacy = false,
  }) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final sync = _sync ?? await _login();
        if (await sync.active) {
          await sync.synchronize(confirmRestore: confirmedRestore);
          return LabStage.workspace;
        }
        final state = await sync.inspect();
        if (state.enabled) {
          if (state.hasLegacyChanges && !reviewLegacy) return LabStage.review;
          await sync.join(reviewLegacy: reviewLegacy);
          return LabStage.workspace;
        }
        if (label == 'B') return LabStage.waiting;
        await _prepareBackup(sync.userId);
        return LabStage.upgrade;
      } on SyncRemoteException catch (e) {
        if (e.code == 'sync_reset_required') return LabStage.restore;
        if (e.status != 401 || attempt != 0) rethrow;
        _sync = null;
      }
    }
    throw const SyncRemoteException('unauthorized');
  }

  /// The first device seeds one ordinary V2 task on a new, synthetic
  /// account. It is uploaded with the real legacy API, then backed up.
  Future<void> _prepareBackup(String uid) async {
    final legacy = DriftSyncBackend(_db);
    await legacy.initializeAccount(uid);
    final client = _client!;
    final pull = SyncPullRunner(local: legacy, remote: client);
    final epoch = (await pull.pull())!;
    final tasks = LocalTaskRepository(_db);
    if ((await legacy.position()).sequence == 0 &&
        (await tasks.getAllLive()).isEmpty) {
      await tasks.createTask(
        CreateTaskInput(
          title: '复核实验数据',
          granularity: Granularity.day,
          periodKey: Granularity.day.periodKeyForDate(DateTime.now()),
        ),
      );
    }
    while (true) {
      final request = await legacy.preparePush(epoch, host.deviceId);
      if (request == null) break;
      await legacy.acknowledge(request, await client.push(request));
      await pull.pull();
    }
    final data = await tasks.exportBackupPayload();
    const BackupValidatorService().parseAndValidateForRestore(data);
    await host.writeBackup(data);
    _backedUp = await legacy.position();
  }

  @override
  Future<void> enable() async {
    await _sync!.upgrade(
      backupConfirmed: true,
      devicesSynced: true,
      backedUpPosition: _backedUp!,
    );
  }

  @override
  Future<bool> get hasLocalWorkspace async =>
      await isPlanningAccount(_db) &&
      await _db
              .customSelect(
                "SELECT 1 FROM sync_meta WHERE key='sync_epoch' "
                "AND NOT EXISTS(SELECT 1 FROM sync_meta WHERE key='planning_rebuild')",
              )
              .getSingleOrNull() !=
          null;

  @override
  Future<int> pending() => DriftSyncBackend(_db).pendingCount();
  @override
  Future<PlanningSnapshot> load() => _db.transaction(() async {
    // A no-op poll must not replace the snapshot underlying an open action
    // preview. A sequence, epoch, local write or date change invalidates it.
    final p = await DriftSyncBackend(_db).position();
    final revision = await _db
        .customSelect(
          'SELECT coalesce(max(revision),0) AS rev FROM sync_outbox',
        )
        .getSingle();
    final value = (
      p.epoch,
      p.sequence,
      revision.read<int>('rev'),
      Granularity.day.periodKeyForDate(DateTime.now()),
    );
    if (_cacheKey != value || _cached == null) {
      _cached = await repository.load();
      _cacheKey = value;
    }
    return _cached!;
  });
  (String?, int, int, String)? _cacheKey;
  PlanningSnapshot? _cached;
  @override
  Future<List<PlanningDraft>> drafts() => _drafts.list();
  @override
  Future<void> resolve(
    PlanningDraft draft,
    bool apply,
    List<ScheduleOverlapApproval> approvals,
  ) => _drafts.resolve(draft, apply: apply, approvals: approvals);
  @override
  Future<void> simulateRestore() async {
    await host.restore();
    _sync = null;
  }

  @override
  Future<void> close() async {
    _closed = true;
    _client?.dispose();
    await _db.close();
  }
}
