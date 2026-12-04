import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/config/app_env.dart';
import 'package:plantree/core/platform/sync_profile_store.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/account_session_manager.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/sync_profile.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/sync_engine.dart';

void main() {
  const String username = 'planner';
  const String email = 'planner@example.com';
  const String oldPassword = 'OldPass000!';
  const String newPassword = 'NewPass000!';
  final AppEnvironment environment = AppEnvironment.resolve(
    isReleaseBuild: false,
  );
  late _FaultyProfileStore store;
  late AccountSessionManager manager;
  late AccountWorkspace offline;
  late AccountWorkspace current;
  late Uri server;
  late File metadata;
  late _Vault vault;
  late bool failWorkspace;
  late String serverPassword;

  Future<void> signIn(String password) => manager.connect(
    server: server,
    username: username,
    password: password,
    register: false,
    importChoice: OfflineImportChoice.accountOnly,
    rememberPassword: true,
  );

  Future<void> changePassword() => manager.changePassword(
    currentPassword: oldPassword,
    newPassword: newPassword,
  );

  Future<void> initializeManager() async {
    final AccountSessionManager instance = AccountSessionManager(
      environment: environment,
      store: store,
      offline: offline,
      openDatabase: (_) => AppDatabase(NativeDatabase.memory()),
      onWorkspace: (AccountWorkspace next) async {
        if (failWorkspace && identical(next, offline)) {
          throw StateError('injected workspace publication failure');
        }
        current = next;
      },
    );
    addTearDown(instance.close);
    manager = instance;
    current = await instance.initialize();
    await instance.setNetworkActive(false);
  }

  setUp(() async {
    final Directory temp = await Directory.systemTemp.createTemp('pt_pw_test_');
    addTearDown(() => temp.delete(recursive: true));
    final HttpServer httpServer = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(() => httpServer.close(force: true));
    server = Uri.parse('http://127.0.0.1:${httpServer.port}');
    serverPassword = oldPassword;
    httpServer.listen((HttpRequest request) async {
      final String raw = await utf8.decoder.bind(request).join();
      final Map<String, Object?> body = raw.isEmpty
          ? <String, Object?>{}
          : jsonDecode(raw) as Map<String, Object?>;
      final HttpResponse response = request.response;
      response.headers.contentType = ContentType.json;
      switch (request.uri.path) {
        case '/api/v1/auth/login' when body['password'] != serverPassword:
          response.statusCode = HttpStatus.unauthorized;
          response.write('{"error":"invalid_credentials"}');
        case '/api/v1/auth/login':
        case '/api/v1/auth/refresh':
          response.write(
            jsonEncode(<String, Object?>{
              'access_token': 'access-token',
              'refresh_token': 'refresh-token',
              'expires_in': 600,
              'user': <String, Object?>{
                'id': 'u1',
                'username': username,
                'email': email,
              },
            }),
          );
        case '/api/v1/auth/change-password':
          serverPassword = body['new_password']! as String;
          response.write('{}');
        default:
          response.statusCode = HttpStatus.notFound;
          response.write('{}');
      }
      await response.close();
    });

    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    offline = AccountWorkspace(
      database,
      LocalTaskRepository(database),
      LocalSettingsRepository(database),
    );
    failWorkspace = false;
    metadata = File('${temp.path}${Platform.pathSeparator}profile.json');
    vault = _Vault();
    store = _FaultyProfileStore(metadata, environment, vault);
    // The fake server handles authentication only. Resume is tested below.
    await initializeManager();
    await signIn(oldPassword);
    await current.tasks.createTask(
      const CreateTaskInput(
        title: 'Keep this task available',
        granularity: Granularity.day,
        periodKey: '2026-12-04',
      ),
    );
  });

  for (final bool failSave in <bool>[true, false]) {
    final String failure = failSave ? 'profile save' : 'workspace publication';
    test(
      'remote password change keeps the bound database after $failure failure',
      () async {
        final AccountWorkspace online = current;
        final SyncAccount account = manager.state.account!;
        store.failOfflineSave = failSave;
        failWorkspace = !failSave;

        await expectLater(
          changePassword(),
          throwsA(
            isA<SyncRemoteException>().having(
              (SyncRemoteException error) => error.code,
              'code',
              'password_changed',
            ),
          ),
        );
        expect(serverPassword, newPassword);
        expect(current, same(online));
        expect(await current.tasks.getAllLive(), hasLength(1));
        expect(manager.state.account?.userId, account.userId);
        expect(manager.state.sync.phase, SyncPhase.needsAttention);
        expect(
          manager.state.passwordChange,
          AccountPasswordChange.requiresSignIn,
        );
        expect(manager.savedRememberPassword, isFalse);
        expect(
          (await store.loadOrCreate()).activeAccount?.userId,
          account.userId,
        );
        expect(await store.readRefresh(account), isNull);
        expect(await store.readSavedPassword(server, username), isNull);
        expect(await store.readSavedPassword(server, email), isNull);

        final int readsBeforeResume = store.refreshReads;
        await manager.setNetworkActive(true);
        await manager.syncNow();
        expect(store.refreshReads, readsBeforeResume);
        expect(manager.state.sync.phase, SyncPhase.needsAttention);
        await manager.setNetworkActive(false);
        await expectLater(
          signIn(oldPassword),
          throwsA(isA<SyncRemoteException>()),
        );
        expect(store.refreshReads, readsBeforeResume);
        expect(await current.tasks.getAllLive(), hasLength(1));

        await signIn(newPassword);
        expect(current, same(online));
        expect(manager.state.passwordChange, isNull);
        expect(await current.tasks.getAllLive(), hasLength(1));
        expect(await store.readRefresh(account), 'refresh-token');
        expect(
          await manager.loadSavedPassword(server: server, identifier: username),
          newPassword,
        );
      },
    );
  }

  test(
    'credential deletion errors still allow sign-out and clear other aliases',
    () async {
      final SyncAccount account = manager.state.account!;
      store.failRefreshDelete = true;
      store.failPasswordDeletes.add(username);

      await expectLater(changePassword(), throwsA(isA<SyncRemoteException>()));
      expect(serverPassword, newPassword);
      expect(current, same(offline));
      expect(manager.state.account, isNull);
      expect(manager.state.sync.phase, SyncPhase.offline);
      expect(
        manager.state.passwordChange,
        AccountPasswordChange.signedOutWithCredentialWarning,
      );
      expect((await store.loadOrCreate()).activeAccount, isNull);
      expect(await store.readRefresh(account), 'refresh-token');
      expect(await store.readSavedPassword(server, email), isNull);
      expect(await store.readSavedPassword(server, username), oldPassword);
      expect(
        await manager.loadSavedPassword(server: server, identifier: 'PLANNER'),
        isNull,
      );
      final int readsBeforeResume = store.refreshReads;
      await manager.setNetworkActive(true);
      expect(store.refreshReads, readsBeforeResume);
    },
  );

  test(
    'a late password lookup cannot return a password deleted by a change',
    () async {
      final pause = (started: Completer<void>(), release: Completer<void>());
      addTearDown(() {
        if (!pause.release.isCompleted) pause.release.complete();
      });
      store.passwordReadPause = pause;
      final Future<String?> lookup = manager.loadSavedPassword(
        server: server,
        identifier: username,
      );
      await pause.started.future;

      await changePassword();
      expect(manager.state.passwordChange, AccountPasswordChange.signedOut);
      expect(await store.isSavedPasswordBlocked(server, username), isFalse);
      pause.release.complete();
      expect(await lookup, isNull);
    },
  );

  test('failed deletions block both aliases across a new manager', () async {
    await store.writeSavedPassword(server, 'other', 'OtherPass000!');
    store.failPasswordDeletes.addAll(<String>[username, email]);
    failWorkspace = true;
    await expectLater(changePassword(), throwsA(isA<SyncRemoteException>()));
    expect(manager.state.passwordChange, AccountPasswordChange.requiresSignIn);

    // An explicit return to the offline workspace clears the live-session
    // guard independently of the saved-password blocks.
    failWorkspace = false;
    await manager.disconnect();
    expect(manager.state.account, isNull);
    expect(
      manager.state.passwordChange,
      AccountPasswordChange.signedOutWithCredentialWarning,
    );
    expect(await store.readSavedPassword(server, username), oldPassword);
    expect(await store.readSavedPassword(server, email), oldPassword);
    await manager.close();

    store = _FaultyProfileStore(metadata, environment, vault);
    await initializeManager();
    expect(current, same(offline));
    for (final String alias in <String>[' PLANNER ', 'PLANNER@EXAMPLE.COM']) {
      expect(await store.isSavedPasswordBlocked(server, alias), isTrue);
      expect(
        await manager.loadSavedPassword(server: server, identifier: alias),
        isNull,
      );
    }
    expect(
      await manager.loadSavedPassword(server: server, identifier: 'other'),
      'OtherPass000!',
    );

    await signIn(newPassword);
    for (final String alias in <String>[username, email]) {
      expect(await store.isSavedPasswordBlocked(server, alias), isFalse);
      expect(
        await manager.loadSavedPassword(server: server, identifier: alias),
        newPassword,
      );
    }
  });
}

class _FaultyProfileStore extends SyncProfileStore {
  _FaultyProfileStore(File metadata, AppEnvironment environment, _Vault vault)
    : super(metadata: metadata, environment: environment, vault: vault);

  bool failOfflineSave = false;
  bool failRefreshDelete = false;
  final Set<String> failPasswordDeletes = <String>{};
  ({Completer<void> started, Completer<void> release})? passwordReadPause;
  int refreshReads = 0;

  @override
  Future<void> save(SyncProfile profile) async {
    if (failOfflineSave && profile.activeAccount == null) {
      throw StateError('injected profile save failure');
    }
    await super.save(profile);
  }

  @override
  Future<String?> readRefresh(SyncAccount account) {
    refreshReads++;
    return super.readRefresh(account);
  }

  @override
  Future<void> writeRefresh(SyncAccount account, String? token) async {
    if (token == null && failRefreshDelete) {
      throw StateError('injected refresh deletion failure');
    }
    await super.writeRefresh(account, token);
  }

  @override
  Future<void> writeSavedPassword(
    Uri server,
    String identifier,
    String? password,
  ) async {
    if (password == null && failPasswordDeletes.contains(identifier)) {
      throw StateError('injected password deletion failure');
    }
    await super.writeSavedPassword(server, identifier, password);
  }

  @override
  Future<String?> readSavedPassword(Uri server, String identifier) async {
    final String? password = await super.readSavedPassword(server, identifier);
    final pause = passwordReadPause;
    if (pause != null) {
      passwordReadPause = null;
      pause.started.complete();
      await pause.release.future;
    }
    return password;
  }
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
