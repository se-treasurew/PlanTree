import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/config/app_env.dart';
import 'package:plantree/core/platform/sync_profile_store.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/account_session_manager.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:uuid/uuid.dart';

void main() {
  final String? testServer = Platform.environment['PLANTREE_TEST_SERVER'];
  final String? legacyServer =
      Platform.environment['PLANTREE_TEST_LEGACY_SERVER'];

  test(
    'legacy service keeps ordinary sync and protects colored offline import',
    () async {
      final Directory temp = await Directory.systemTemp.createTemp(
        'pt_legacy_color_',
      );
      addTearDown(() => temp.delete(recursive: true));
      final AppEnvironment environment = AppEnvironment.resolve(
        isReleaseBuild: false,
      );
      final AppDatabase database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final AccountWorkspace offline = AccountWorkspace(
        database,
        LocalTaskRepository(database),
        LocalSettingsRepository(database),
      );
      AccountWorkspace current = offline;
      final AccountSessionManager manager = AccountSessionManager(
        environment: environment,
        store: SyncProfileStore(
          metadata: File('${temp.path}${Platform.pathSeparator}profile.json'),
          environment: environment,
          vault: _Vault(),
        ),
        offline: offline,
        openDatabase: (_) => AppDatabase(NativeDatabase.memory()),
        onWorkspace: (workspace) async => current = workspace,
      );
      addTearDown(manager.close);
      await manager.initialize();
      await offline.tasks.createTask(
        const CreateTaskInput(
          title: 'Offline color',
          granularity: Granularity.day,
          periodKey: '2026-12-07',
          color: TaskColor.green,
        ),
      );
      const Uuid uuid = Uuid();
      final String userName =
          'it_${uuid.v4().replaceAll('-', '').substring(0, 20)}';
      final String password = 'integration-test-${uuid.v4()}';
      Future<void> register(OfflineImportChoice choice) => manager.connect(
        server: Uri.parse(legacyServer!),
        username: userName,
        password: password,
        register: true,
        importChoice: choice,
      );

      await expectLater(
        register(OfflineImportChoice.merge),
        throwsA(
          isA<SyncRemoteException>().having(
            (error) => error.code,
            'code',
            'task_colors_unsupported',
          ),
        ),
      );
      expect(current, same(offline));
      expect(manager.state.taskColorsAvailable, isTrue);
      expect((await offline.tasks.getAllLive()).single.color, TaskColor.green);

      // Registration was stopped before mutating the old service.
      await register(OfflineImportChoice.accountOnly);
      await current.tasks.createTask(
        const CreateTaskInput(
          title: 'Ordinary legacy task',
          granularity: Granularity.day,
          periodKey: '2026-12-07',
        ),
      );
      await manager.syncNow();
      await manager.syncNow();
      expect(manager.state.taskColorsSupported, isFalse);
      expect(manager.state.taskColorsAvailable, isFalse);
      expect(
        await current.backend!.pendingCount(),
        0,
        reason: manager.state.sync.error,
      );
      expect(
        (await current.tasks.getAllLive()).single.title,
        'Ordinary legacy task',
      );
    },
    skip: legacyServer == null
        ? 'Set PLANTREE_TEST_LEGACY_SERVER to a v2.0.5 test instance.'
        : false,
  );

  test(
    'workspace switching keeps task data and device preferences scoped',
    () async {
      final Uri server = Uri.parse(testServer!);
      final bool previousWarning =
          driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(() {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousWarning;
      });
      final Directory temp = await Directory.systemTemp.createTemp(
        'pt_switch_',
      );
      addTearDown(() => temp.delete(recursive: true));
      File file(String name) =>
          File('${temp.path}${Platform.pathSeparator}$name');
      AppDatabase open(String name) =>
          AppDatabase(NativeDatabase(file('$name.sqlite')));
      final AppEnvironment environment = AppEnvironment.resolve(
        isReleaseBuild: false,
      );
      final AppDatabase deviceDb = open(environment.databaseName);
      final AccountWorkspace offline = AccountWorkspace(
        deviceDb,
        LocalTaskRepository(deviceDb),
        LocalSettingsRepository(deviceDb),
      );
      addTearDown(deviceDb.close);
      final List<Map<String, dynamic>> backups = <Map<String, dynamic>>[];
      final SyncProfileStore store = SyncProfileStore(
        metadata: file('profile.json'),
        environment: environment,
        vault: _Vault(),
      );
      AccountWorkspace current = offline;
      final AccountSessionManager manager = AccountSessionManager(
        environment: environment,
        store: store,
        offline: offline,
        openDatabase: open,
        writeImportBackup: (Map<String, dynamic> data) async =>
            backups.add(data),
        onWorkspace: (AccountWorkspace next) async => current = next,
      );
      addTearDown(manager.close);
      expect(await manager.initialize(), same(offline));
      await offline.tasks.createTask(
        const CreateTaskInput(
          title: 'Offline source',
          granularity: Granularity.day,
          periodKey: '2026-12-02',
          color: TaskColor.purple,
        ),
      );
      await offline.settings.setWindowCloseBehavior(WindowCloseBehavior.exit);

      const Uuid uuid = Uuid();
      String username() =>
          'it_${uuid.v4().replaceAll('-', '').substring(0, 20)}';
      final String userA = username();
      final String userB = username();
      final String password = 'integration-test-${uuid.v4()}';
      await manager.connect(
        server: server,
        username: userA,
        password: password,
        register: true,
        importChoice: OfflineImportChoice.merge,
      );
      final String idA = manager.state.account!.userId;
      expect(await current.tasks.getAllLive(), hasLength(1));
      expect((await current.tasks.getAllLive()).single.color, TaskColor.purple);
      expect(manager.state.taskColorsAvailable, isTrue);
      expect(backups, hasLength(1));
      await manager.setNetworkActive(false);
      await current.tasks.createTask(
        const CreateTaskInput(
          title: 'Account A only',
          granularity: Granularity.day,
          periodKey: '2026-12-02',
        ),
      );
      await manager.syncNow();
      expect(await current.backend!.pendingCount(), greaterThan(0));
      await manager.setNetworkActive(true);
      await manager.syncNow();
      expect(await current.backend!.pendingCount(), 0);

      await manager.connect(
        server: server,
        username: userB,
        password: password,
        register: true,
        importChoice: OfflineImportChoice.accountOnly,
      );
      expect(manager.state.account!.userId, isNot(idA));
      expect(await current.tasks.getAllLive(), isEmpty);
      expect(
        (await current.settings.getSettings()).windowCloseBehavior,
        WindowCloseBehavior.exit,
      );
      await current.settings.setWindowCloseBehavior(
        WindowCloseBehavior.hideToTray,
      );
      expect(
        (await offline.settings.getSettings()).windowCloseBehavior,
        WindowCloseBehavior.hideToTray,
      );

      await manager.disconnect();
      expect(current, same(offline));
      expect(manager.state.account, isNull);
      expect(await current.tasks.getAllLive(), hasLength(1));

      await manager.connect(
        server: server,
        username: userA,
        password: password,
        register: false,
        importChoice: OfflineImportChoice.merge,
      );
      expect(manager.state.account!.userId, idA);
      expect(await current.tasks.getAllLive(), hasLength(2));
      expect(backups, hasLength(1));
    },
    skip: testServer == null ? 'Requires a disposable Go sync server.' : false,
  );

  test(
    'saves encrypted password on opt-in login, preserves on disconnect, and clears on uncheck/change/reset',
    () async {
      final bool previousWarning =
          driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(() {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousWarning;
      });

      final HttpServer httpServer = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => httpServer.close(force: true));
      httpServer.listen((HttpRequest req) async {
        final String path = req.uri.path;
        await req.drain<void>();
        req.response.headers.contentType = ContentType.json;
        final Map<String, Object?> userJson = <String, Object?>{
          'id': 'u-1',
          'username': 'planner',
          'email': 'planner@example.com',
        };
        if (path == '/api/v1/auth/login' || path == '/api/v1/auth/refresh') {
          req.response.write(
            jsonEncode(<String, Object?>{
              'access_token': 'acc-tok',
              'refresh_token': 'ref-tok',
              'expires_in': 600,
              'user': userJson,
            }),
          );
        } else if (path == '/api/v1/auth/change-password' ||
            path == '/api/v1/auth/reset-password' ||
            path == '/api/v1/auth/logout') {
          req.response.write(jsonEncode(<String, Object?>{'ok': true}));
        } else if (path == '/api/v1/sync/pull') {
          req.response.write(
            jsonEncode(<String, Object?>{
              'cursor': 0,
              'has_more': false,
              'epoch': 'e1',
              'changes': <Object?>[],
            }),
          );
        } else if (path == '/api/v1/sync/push') {
          req.response.write(
            jsonEncode(<String, Object?>{
              'cursor': 0,
              'epoch': 'e1',
              'results': <Object?>[],
            }),
          );
        } else {
          req.response.statusCode = HttpStatus.notFound;
          req.response.write(jsonEncode(<String, Object?>{'code': 'not_found'}));
        }
        await req.response.close();
      });

      final Directory temp = await Directory.systemTemp.createTemp('pt_pw_mgr_');
      addTearDown(() => temp.delete(recursive: true));
      File file(String name) =>
          File('${temp.path}${Platform.pathSeparator}$name');
      AppDatabase open(String name) =>
          AppDatabase(NativeDatabase(file('$name.sqlite')));
      final AppEnvironment environment = AppEnvironment.resolve(
        isReleaseBuild: false,
      );
      final AppDatabase deviceDb = open(environment.databaseName);
      final AccountWorkspace offline = AccountWorkspace(
        deviceDb,
        LocalTaskRepository(deviceDb),
        LocalSettingsRepository(deviceDb),
      );
      addTearDown(deviceDb.close);

      final _Vault vault = _Vault();
      final SyncProfileStore store = SyncProfileStore(
        metadata: file('profile.json'),
        environment: environment,
        vault: vault,
      );
      final AccountSessionManager manager = AccountSessionManager(
        environment: environment,
        store: store,
        offline: offline,
        openDatabase: open,
        onWorkspace: (_) async {},
      );
      addTearDown(manager.close);
      await manager.initialize();

      final Uri server = Uri.parse('http://127.0.0.1:${httpServer.port}');
      await manager.connect(
        server: server,
        username: 'planner',
        password: 'SavedPass!99',
        register: false,
        importChoice: OfflineImportChoice.accountOnly,
        rememberPassword: true,
      );
      expect(manager.savedRememberPassword, isTrue);
      expect(await file('profile.json').readAsString(), isNot(contains('SavedPass!99')));

      await manager.disconnect();
      expect(manager.savedRememberPassword, isTrue);
      expect(
        await manager.loadSavedPassword(server: server, identifier: 'planner'),
        'SavedPass!99',
      );
      expect(
        await manager.loadSavedPassword(
          server: server,
          identifier: 'PLANNER@EXAMPLE.COM',
        ),
        'SavedPass!99',
      );

      // Reconnecting with rememberPassword=false clears stored password.
      await manager.connect(
        server: server,
        username: 'planner',
        password: 'SavedPass!99',
        register: false,
        importChoice: OfflineImportChoice.accountOnly,
        rememberPassword: false,
      );
      expect(manager.savedRememberPassword, isFalse);
      expect(
        await manager.loadSavedPassword(server: server, identifier: 'planner'),
        isNull,
      );

      // Re-save, then changePassword clears saved password and unsets flag.
      await manager.connect(
        server: server,
        username: 'planner',
        password: 'SavedPass!99',
        register: false,
        importChoice: OfflineImportChoice.accountOnly,
        rememberPassword: true,
      );
      await manager.changePassword(
        currentPassword: 'SavedPass!99',
        newPassword: 'BrandNewPass!88',
      );
      expect(manager.savedRememberPassword, isFalse);
      expect(
        await manager.loadSavedPassword(server: server, identifier: 'planner'),
        isNull,
      );
      expect(
        await manager.loadSavedPassword(
          server: server,
          identifier: 'planner@example.com',
        ),
        isNull,
      );

      // Re-save, disconnect, then resetPasswordByEmail clears stored password.
      await manager.connect(
        server: server,
        username: 'planner',
        password: 'BrandNewPass!88',
        register: false,
        importChoice: OfflineImportChoice.accountOnly,
        rememberPassword: true,
      );
      await manager.disconnect();
      await manager.resetPasswordByEmail(
        server: server,
        email: 'planner@example.com',
        code: '123456',
        newPassword: 'ResetPass!77',
      );
      expect(
        await manager.loadSavedPassword(server: server, identifier: 'planner'),
        isNull,
      );
      expect(
        await manager.loadSavedPassword(
          server: server,
          identifier: 'planner@example.com',
        ),
        isNull,
      );
    },
  );
}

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
