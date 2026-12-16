import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_env.dart';
import '../../core/platform/http_sync_client.dart';
import '../../core/platform/sync_profile_store.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/planning_draft.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/models/sync_profile.dart';
import '../../domain/repositories/account_sync_controller.dart';
import '../../domain/repositories/planning_account_controller.dart';
import '../../domain/repositories/planning_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/sync_backend.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/backup_validator_service.dart';
import '../../domain/services/sync_engine.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import '../repositories/account_settings_repository.dart';
import '../repositories/local_planning_repository.dart';
import '../repositories/local_settings_repository.dart';
import '../repositories/local_task_repository.dart';
import '../repositories/planning_drafts.dart';
import 'cloud_sync_engine.dart';
import 'local_sync_backend.dart';
import 'planning_sync.dart';
import 'sync_account_actions.dart';
import 'sync_pull_runner.dart';
import 'sync_record.dart' show readObjects;

part 'account_planning.dart';

class AccountWorkspace {
  AccountWorkspace(
    this.database,
    this.tasks,
    this.settings, {
    this.backend,
    this.id,
    this._planning,
  });

  /// Enable journaling before any ordinary calendar or note writes.
  static Future<AccountWorkspace> local(AppDatabase db) async {
    await db.transaction(() async {
      await requireOfflinePlanning(db);
      await markLocalPlanning(db);
    });
    return AccountWorkspace(
      db,
      LocalTaskRepository(db),
      LocalSettingsRepository(db),
      planning: LocalPlanningRepository(db),
    );
  }

  PlanningWorkspaceRepository? _planning;
  PlanningWorkspaceRepository? get planning => _planning;

  final AppDatabase database;
  final TaskRepository tasks;
  final SettingsRepository settings;
  final DriftSyncBackend? backend;
  final String? id;
}

/// Owns the active account transport. The workspace callback atomically changes
/// which repository set the UI and platform consumers read.
class AccountSessionManager implements AccountSyncController {
  AccountSessionManager({
    required this.environment,
    required this.store,
    required this.offline,
    required this.onWorkspace,
    AppDatabase Function(String name)? openDatabase,
    this._writeImportBackup,
  }) : _openDatabase = openDatabase ?? _openDefaultDatabase;

  final AppEnvironment environment;
  final SyncProfileStore store;
  final AccountWorkspace offline;
  late final PlanningAccountController planning = _AccountPlanning(this);
  final Future<void> Function(AccountWorkspace) onWorkspace;
  final AppDatabase Function(String name) _openDatabase;
  final Future<void> Function(Map<String, dynamic>)? _writeImportBackup;
  final StreamController<AccountSyncState> _changes =
      StreamController.broadcast();
  final Set<(Uri, String)> _invalidatedSavedPasswords = <(Uri, String)>{};
  late SyncProfile _profile;
  AccountWorkspace? _online;
  CloudSyncEngine? _engine;
  StreamSubscription<SyncStatus>? _statusSubscription;
  Future<void>? _operation;
  SyncStatus _status = const SyncStatus(phase: SyncPhase.offline);
  bool _closed = false;
  bool _networkActive = true;
  bool _syncRequiresSignIn = false;
  int _savedPasswordRevocation = 0;
  AccountPasswordChange? _passwordChange;
  bool? _taskColorsSupported;
  Future<void> _lifecycle = Future<void>.value();

  @override
  AccountSyncState get state => AccountSyncState(
    account: _profile.activeAccount,
    sync: _status,
    changing: _operation != null,
    passwordChange: _passwordChange,
    planningActive: _online?.planning != null,
    taskColorsSupported: _profile.activeAccount == null
        ? null
        : _taskColorsSupported,
  );

  @override
  Stream<AccountSyncState> get changes => _changes.stream;

  @override
  Uri? get defaultServer {
    const String configured = String.fromEnvironment('PLANTREE_SERVER_URL');
    return _profile.lastServer ??
        (configured.isEmpty ? null : Uri.tryParse(configured));
  }

  @override
  String? get savedUsername =>
      _profile.activeAccount?.username ?? _profile.lastUsername;

  @override
  bool get savedAllowInsecureHttp =>
      _profile.activeAccount?.allowInsecureHttp ??
      _profile.lastAllowInsecureHttp;

  @override
  bool get savedRememberPassword => _profile.rememberPassword;

  @override
  Future<String?> loadSavedPassword({
    required Uri server,
    required String identifier,
    bool allowInsecureHttp = false,
  }) async {
    final String trimmed = identifier.trim();
    if (trimmed.isEmpty) return null;
    try {
      final Uri canonical = HttpSyncClient.normalizeServerUri(
        server,
        allowInsecureLocal: environment.allowInsecureLocal,
        allowInsecureHttp: allowInsecureHttp,
      );
      final key = (canonical, trimmed.toLowerCase());
      final int revocation = _savedPasswordRevocation;
      if (_invalidatedSavedPasswords.contains(key) ||
          await store.isSavedPasswordBlocked(canonical, trimmed) ||
          revocation != _savedPasswordRevocation) {
        return null;
      }
      final String? saved = await store.readSavedPassword(canonical, trimmed);
      if (saved == null ||
          await store.isSavedPasswordBlocked(canonical, trimmed) ||
          _invalidatedSavedPasswords.contains(key) ||
          revocation != _savedPasswordRevocation) {
        return null;
      }
      return saved;
    } on Object {
      return null;
    }
  }

  Future<AccountWorkspace> initialize() async {
    _profile = await store.loadOrCreate();
    final SyncAccount? account = _profile.activeAccount;
    if (account == null) return offline;
    final AccountWorkspace online = await _open(account);
    _online = online;
    final HttpSyncClient client = await _resumeClient(account);
    _attach(online, client, start: false);
    return online;
  }

  void start() {
    if (_networkActive) _engine?.start();
  }

  Future<void> setNetworkActive(bool value) {
    _networkActive = value;
    return _lifecycle = _lifecycle
        .then<void>((_) async {
          if (_closed || _operation != null) return;
          if (!_networkActive) {
            await _stopSync();
            return;
          }
          final SyncAccount? account = _profile.activeAccount;
          final AccountWorkspace? online = _online;
          if (account == null || online == null || _syncRequiresSignIn) return;
          if (_engine == null) {
            final HttpSyncClient client = await _resumeClient(account);
            if (_closed ||
                !_networkActive ||
                _operation != null ||
                _syncRequiresSignIn ||
                !identical(online, _online)) {
              client.dispose();
              return;
            }
            _attach(online, client);
          } else {
            _engine!.start();
            unawaited(_engine!.synchronize());
          }
        })
        .catchError((Object _) {
          if (_closed) return;
          _status = const SyncStatus(
            phase: SyncPhase.needsAttention,
            error: '无法恢复同步连接',
          );
          _emit();
        });
  }

  @override
  Future<int> offlineTaskCount() async =>
      (await offline.tasks.getAllLive()).length;

  @override
  Future<SyncServerHealth> checkServer(
    Uri server, {
    bool allowInsecureHttp = false,
  }) async {
    final HttpSyncClient client = _client(
      server,
      allowInsecureHttp: allowInsecureHttp,
    );
    try {
      final SyncServerHealth health = await client.health();
      final bool persistedHttp =
          client.serverUri.scheme == 'http' && allowInsecureHttp;
      final SyncProfile updated = SyncProfile(
        deviceId: _profile.deviceId,
        activeAccount: _profile.activeAccount,
        lastServer: client.serverUri,
        lastUsername: _profile.lastUsername,
        lastAllowInsecureHttp: persistedHttp,
        rememberPassword: _profile.rememberPassword,
      );
      await store.save(updated);
      _profile = updated;
      return health;
    } finally {
      client.dispose();
    }
  }

  @override
  Future<void> sendEmailCode({
    required Uri server,
    required String email,
    required String purpose,
    bool allowInsecureHttp = false,
  }) async {
    final HttpSyncClient client = _client(
      server,
      allowInsecureHttp: allowInsecureHttp,
    );
    try {
      await client.sendEmailCode(email: email, purpose: purpose);
    } finally {
      client.dispose();
    }
  }

  @override
  Future<void> resetPasswordByEmail({
    required Uri server,
    required String email,
    required String code,
    required String newPassword,
    bool allowInsecureHttp = false,
  }) async {
    final HttpSyncClient client = _client(
      server,
      allowInsecureHttp: allowInsecureHttp,
    );
    try {
      await client.resetPasswordByEmail(
        email: email,
        code: code,
        newPassword: newPassword,
      );
      await _writeSavedPasswordForIdentifiers(client.serverUri, <String?>[
        email,
        if (_profile.lastServer == client.serverUri) _profile.lastUsername,
      ], null);
    } finally {
      client.dispose();
    }
  }

  @override
  Future<void> sendBindEmailCode(String email) => _serialize(() async {
    final SyncAccount? account = _profile.activeAccount;
    final AccountWorkspace? online = _online;
    if (account == null || online == null) {
      throw const SyncRemoteException('sign_in_required', '请先登录在线账号。');
    }
    await _stopSync();
    final HttpSyncClient client = await _resumeClient(account);
    try {
      await client.sendBindEmailCode(email);
    } finally {
      if (!_closed && identical(_online, online)) {
        _attach(online, client);
      } else {
        client.dispose();
      }
    }
  });

  @override
  Future<void> bindEmail({
    required String email,
    required String code,
    required String currentPassword,
  }) => _serialize(() async {
    final SyncAccount? account = _profile.activeAccount;
    final AccountWorkspace? online = _online;
    if (account == null || online == null) {
      throw const SyncRemoteException('sign_in_required', '请先登录在线账号。');
    }
    await _stopSync();
    final HttpSyncClient client = await _resumeClient(account);
    try {
      final SyncUser updated = await client.bindEmail(
        email: email,
        code: code,
        currentPassword: currentPassword,
      );
      final SyncAccount nextAccount = SyncAccount(
        server: account.server,
        userId: account.userId,
        username: updated.username,
        email: updated.email,
        allowInsecureHttp: account.allowInsecureHttp,
      );
      final SyncProfile nextProfile = SyncProfile(
        deviceId: _profile.deviceId,
        activeAccount: nextAccount,
        lastServer: nextAccount.server,
        lastUsername: nextAccount.username,
        lastAllowInsecureHttp: nextAccount.allowInsecureHttp,
        rememberPassword: _profile.rememberPassword,
      );
      await store.save(nextProfile);
      _profile = nextProfile;
    } finally {
      if (!_closed && identical(_online, online)) {
        _attach(online, client);
      } else {
        client.dispose();
      }
    }
  });

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) => _serialize(() async {
    final SyncAccount? account = _profile.activeAccount;
    final AccountWorkspace? online = _online;
    if (account == null || online == null) {
      throw const SyncRemoteException('sign_in_required', '请先登录在线账号。');
    }
    await _stopSync();
    final HttpSyncClient client = await _resumeClient(account);
    try {
      await client.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    } on Object {
      if (!_closed) {
        _attach(online, client);
      } else {
        client.dispose();
      }
      rethrow;
    }

    // The server has revoked this session even if local sign-out fails.
    client.dispose();
    _syncRequiresSignIn = true;
    _passwordChange = AccountPasswordChange.requiresSignIn;
    const String signInMessage = '密码已修改，请使用新密码重新登录或切回离线。';
    _status = const SyncStatus(
      phase: SyncPhase.needsAttention,
      error: signInMessage,
    );
    final SyncProfile next = _profileAfterPasswordChange(account);
    _profile = _profileAfterPasswordChange(account, keepAccount: true);
    final bool credentialsCleared = await _clearRevokedCredentials(account);
    try {
      await store.save(next);
      try {
        await onWorkspace(offline);
      } on Object {
        await store.save(_profile);
        rethrow;
      }
    } on Object {
      throw const SyncRemoteException('password_changed', signInMessage);
    }

    _profile = next;
    _online = null;
    _syncRequiresSignIn = false;
    _status = const SyncStatus(phase: SyncPhase.offline);
    _passwordChange = credentialsCleared
        ? AccountPasswordChange.signedOut
        : AccountPasswordChange.signedOutWithCredentialWarning;
    await online.database.close();
    if (!credentialsCleared) {
      throw const SyncRemoteException(
        'password_changed',
        '密码已修改并切回离线，部分已保存凭据暂时无法清除。请使用新密码重新登录。',
      );
    }
  });

  SyncProfile _profileAfterPasswordChange(
    SyncAccount account, {
    bool keepAccount = false,
  }) => SyncProfile(
    deviceId: _profile.deviceId,
    activeAccount: keepAccount ? account : null,
    lastServer: account.server,
    lastUsername: account.username,
    lastAllowInsecureHttp: account.allowInsecureHttp,
  );

  Future<bool> _clearRevokedCredentials(SyncAccount account) async {
    final Set<String> identifiers = _passwordIdentifiers(<String?>[
      account.username,
      account.email,
    ]);
    _savedPasswordRevocation++;
    _invalidatedSavedPasswords.addAll(<(Uri, String)>{
      for (final String identifier in identifiers) (account.server, identifier),
    });
    for (final String identifier in identifiers) {
      await _blockRevokedPassword(account.server, identifier);
    }
    bool cleared = true;
    try {
      await store.writeRefresh(account, null);
    } on Object {
      cleared = false;
    }
    for (final String identifier in identifiers) {
      try {
        await _writeSavedPassword(account.server, identifier, null);
      } on Object {
        cleared = false;
        await _blockRevokedPassword(account.server, identifier);
      }
    }
    return cleared;
  }

  Future<void> _blockRevokedPassword(Uri server, String identifier) async {
    try {
      await store.blockSavedPassword(server, identifier);
    } on Object {
      // The in-memory revocation still prevents autofill in this session.
    }
  }

  @override
  Future<void> connect({
    required Uri server,
    required String username,
    required String password,
    required bool register,
    required OfflineImportChoice importChoice,
    bool allowInsecureHttp = false,
    bool rememberPassword = false,
    String? email,
    String? emailCode,
  }) => _serialize(() async {
    final Uri canonical = HttpSyncClient.normalizeServerUri(
      server,
      allowInsecureLocal: environment.allowInsecureLocal,
      allowInsecureHttp: allowInsecureHttp,
    );
    final bool persistedInsecureHttp =
        canonical.scheme == 'http' && allowInsecureHttp;
    final Map<String, dynamic>? snapshot =
        importChoice == OfflineImportChoice.merge
        ? await _legacyOfflineBackup(offline)
        : null;
    final bool includesColors = readObjects(snapshot?['tasks'])
        .any((SyncJson task) => task['color_key'] != null);
    final SyncAccount? oldAccount = _profile.activeAccount;
    final AccountWorkspace? oldWorkspace = _online;
    // Do not let an earlier session persist a rotated credential while login
    // is issuing a new one for the same account and device.
    await _stopSync();
    SyncAccount? binding;
    String? token;
    AccountWorkspace? candidate;
    bool? importedTaskColorSupport;
    bool installed = false;
    final HttpSyncClient client = _client(
      canonical,
      allowInsecureHttp: persistedInsecureHttp,
      onRefresh: (String? value) async {
        final SyncAccount? account = binding;
        if (account == null) {
          token = value;
        } else {
          await store.writeRefresh(account, value);
        }
      },
    );
    try {
      if (includesColors && !(await client.health()).taskColorsSupported) {
        throw const SyncRemoteException('task_colors_unsupported');
      }
      final SyncSession session = register
          ? await client.register(
              username: username,
              password: password,
              deviceId: _profile.deviceId,
              deviceName: Platform.isAndroid
                  ? 'PlanTree Android'
                  : 'PlanTree Windows',
              email: email,
              emailCode: emailCode,
            )
          : await client.login(
              username: username,
              password: password,
              deviceId: _profile.deviceId,
              deviceName: Platform.isAndroid
                  ? 'PlanTree Android'
                  : 'PlanTree Windows',
            );
      final SyncAccount account = SyncAccount(
        server: client.serverUri,
        userId: session.user.id,
        username: session.user.username,
        email: session.user.email,
        allowInsecureHttp: persistedInsecureHttp,
      );
      final bool replacing =
          oldAccount?.server != account.server ||
          oldAccount?.userId != account.userId;
      candidate = replacing ? await _open(account) : oldWorkspace!;
      if (snapshot != null) {
        if (candidate.planning != null) {
          throw const SyncRemoteException('planning_import_unsupported');
        }
        await SyncPullRunner(
          local: candidate.backend!,
          remote: client,
          onTaskColorSupport: (bool supported) {
            importedTaskColorSupport = supported;
            if (!supported && includesColors) {
              throw const SyncRemoteException('task_colors_unsupported');
            }
          },
        ).pull();
        await SyncAccountActions(candidate.database).importOfflineBackup(
          snapshot,
          beforeImport: () =>
              (_writeImportBackup ?? _saveOfflineBackup)(snapshot),
        );
      }
      await store.writeRefresh(account, token);
      await _writeSavedPasswordForIdentifiers(account.server, <String?>[
        account.username,
        account.email,
        username,
      ], rememberPassword ? password : null);
      binding = account;
      token = null;
      final SyncProfile next = SyncProfile(
        deviceId: _profile.deviceId,
        activeAccount: account,
        lastServer: account.server,
        lastUsername: account.username,
        lastAllowInsecureHttp: persistedInsecureHttp,
        rememberPassword: rememberPassword,
      );
      await store.save(next);
      if (replacing) {
        try {
          await onWorkspace(candidate);
        } catch (_) {
          await store.save(_profile);
          rethrow;
        }
      }
      _profile = next;
      _online = candidate;
      if (replacing || importedTaskColorSupport != null) {
        _taskColorsSupported = importedTaskColorSupport;
      }
      _syncRequiresSignIn = false;
      _passwordChange = null;
      _attach(candidate, client);
      installed = true;
      if (replacing && oldWorkspace != null) {
        await oldWorkspace.database.close();
      }
    } finally {
      if (!installed) {
        client.dispose();
        if (candidate != null && !identical(candidate, oldWorkspace)) {
          await candidate.database.close();
        }
        if (oldWorkspace != null &&
            oldAccount != null &&
            !_closed &&
            !_syncRequiresSignIn) {
          _attach(oldWorkspace, await _resumeClient(oldAccount));
        }
      }
    }
  });

  @override
  Future<void> disconnect() => _serialize(() async {
    final SyncAccount? account = _profile.activeAccount;
    final AccountWorkspace? online = _online;
    if (account == null || online == null) return;
    final bool revoked = _syncRequiresSignIn;
    final String? token = revoked ? null : await store.readRefresh(account);
    await _stopSync();
    try {
      final SyncProfile next = SyncProfile(
        deviceId: _profile.deviceId,
        lastServer: account.server,
        lastUsername: account.username,
        lastAllowInsecureHttp: account.allowInsecureHttp,
        rememberPassword: _profile.rememberPassword,
      );
      await store.save(next);
      try {
        await onWorkspace(offline);
      } catch (_) {
        await store.save(_profile);
        rethrow;
      }
      _profile = next;
      _online = null;
      _syncRequiresSignIn = false;
      _status = const SyncStatus(phase: SyncPhase.offline);
      if (revoked) {
        final bool credentialsCleared = await _clearRevokedCredentials(account);
        _passwordChange = credentialsCleared
            ? AccountPasswordChange.signedOut
            : AccountPasswordChange.signedOutWithCredentialWarning;
      } else {
        _passwordChange = null;
        await store.writeRefresh(account, null);
        if (token != null) unawaited(_revokeOfflineSession(account, token));
      }
    } finally {
      if (_online == null) {
        await online.database.close();
      } else if (!_closed && !_syncRequiresSignIn) {
        _attach(online, await _resumeClient(account));
      }
    }
  });

  Future<void> _revokeOfflineSession(SyncAccount account, String token) async {
    final HttpSyncClient client = _client(
      account.server,
      allowInsecureHttp: account.allowInsecureHttp,
      token: token,
      expectedUser: account.userId,
      timeout: const Duration(seconds: 6),
    );
    try {
      await client.logout();
    } on SyncRemoteException {
      // Local disconnect completes immediately. The server can also revoke the
      // device when it is next used or let the bounded session expire.
    } finally {
      client.dispose();
    }
  }

  @override
  Future<void> syncNow() async {
    final engine = _engine;
    if (engine == null) return;
    await engine.synchronize();
    // The status stream is asynchronous. A caller awaiting this operation
    // must see its outcome even before the next stream notification.
    if (identical(_engine, engine)) _status = engine.currentStatus;
  }

  @override
  Future<List<SyncConflictItem>> conflicts() async {
    final AccountWorkspace? online = _online;
    return online == null
        ? <SyncConflictItem>[]
        : SyncAccountActions(online.database).conflicts();
  }

  @override
  Future<void> resolveConflict(String id, {required bool restore}) async {
    final AccountWorkspace? online = _online;
    if (online == null || _operation != null) return;
    await SyncAccountActions(online.database)
        .resolveConflict(id, restore: restore);
    _emit();
  }

  Future<AccountWorkspace> _open(SyncAccount account) async {
    final String id = store.databaseName(account);
    final AppDatabase database = _openDatabase(id);
    try {
      final DriftSyncBackend backend = DriftSyncBackend(database);
      final enabled = await reopenPlanningAccount(database, account.userId);
      if (!enabled) await backend.initializeAccount(account.userId);
      return AccountWorkspace(
        database,
        LocalTaskRepository(database),
        AccountSettingsRepository(
          offline.settings,
          LocalSettingsRepository(database),
        ),
        backend: backend,
        id: id,
        planning: enabled ? LocalPlanningRepository(database) : null,
      );
    } catch (_) {
      await database.close();
      rethrow;
    }
  }

  Future<HttpSyncClient> _resumeClient(SyncAccount account) async {
    if (_syncRequiresSignIn) {
      throw const SyncRemoteException('sign_in_required', '请重新登录在线账号。');
    }
    return _client(
      account.server,
      allowInsecureHttp: account.allowInsecureHttp,
      token: await store.readRefresh(account),
      expectedUser: account.userId,
      onRefresh: (String? value) => store.writeRefresh(account, value),
    );
  }

  HttpSyncClient _client(
    Uri server, {
    bool allowInsecureHttp = false,
    String? token,
    String? expectedUser,
    Future<void> Function(String?)? onRefresh,
    Duration timeout = const Duration(seconds: 15),
  }) => HttpSyncClient(
    serverUri: server,
    allowInsecureLocal: environment.allowInsecureLocal,
    allowInsecureHttp: allowInsecureHttp,
    initialRefreshToken: token,
    expectedUserId: expectedUser,
    replaceRefreshToken: onRefresh,
    requestTimeout: timeout,
  );

  void _attach(
    AccountWorkspace workspace,
    HttpSyncClient client, {
    bool start = true,
  }) {
    final planningSync = workspace.planning == null
        ? null
        : _planningSync(workspace, client, _profile.activeAccount!);
    if (planningSync != null) _taskColorsSupported = true;
    final CloudSyncEngine engine = CloudSyncEngine(
      local: workspace.backend!,
      remote: planningSync?.remote ?? client,
      planningSync: planningSync?.synchronize,
      deviceId: _profile.deviceId,
      onTaskColorSupport: _updateTaskColorSupport,
    );
    _engine = engine;
    _status = engine.currentStatus;
    _statusSubscription = engine.status.listen((SyncStatus status) {
      if (!identical(_engine, engine)) return;
      _status = status;
      _emit();
    });
    if (start && _networkActive) engine.start();
  }

  PlanningSync _planningSync(
    AccountWorkspace workspace,
    HttpSyncClient client,
    SyncAccount account,
  ) => PlanningSync(
    workspace.database,
    client.planning,
    userId: account.userId,
    deviceId: _profile.deviceId,
  );

  void _updateTaskColorSupport(bool supported) {
    if (_taskColorsSupported == supported) return;
    _taskColorsSupported = supported;
    _emit();
  }

  Future<void> _stopSync() async {
    final CloudSyncEngine? engine = _engine;
    _engine = null;
    final StreamSubscription<SyncStatus>? status = _statusSubscription;
    _statusSubscription = null;
    await status?.cancel();
    await engine?.close();
  }

  Future<void> _serialize(Future<void> Function() action) async {
    if (_closed || _operation != null) {
      throw const SyncRemoteException('session_busy', '账号操作正在进行，请稍候。');
    }
    final Future<void> current = Future<void>.microtask(action);
    _operation = current;
    _emit();
    try {
      await current;
    } finally {
      _operation = null;
      _emit();
    }
  }

  void _emit() {
    if (!_closed) _changes.add(state);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _operation;
    } on Object {
      // The initiating UI owns the error. Exit still disposes both databases.
    }
    await _lifecycle;
    await _stopSync();
    await _online?.database.close();
    unawaited(_changes.close());
  }

  Future<void> _saveOfflineBackup(Map<String, dynamic> payload) async {
    final Directory support = await getApplicationSupportDirectory();
    final String subdirectory = environment.isSandbox
        ? 'imports-${environment.profile}'
        : 'imports';
    final Directory target = Directory(
      '${support.path}${Platform.pathSeparator}$subdirectory',
    );
    await target.create(recursive: true);
    final File file = File(
      '${target.path}${Platform.pathSeparator}plantree_backup_${const Uuid().v7()}.json',
    );
    await file.writeAsString(jsonEncode(payload), flush: true);
  }

  Future<void> _writeSavedPasswordForIdentifiers(
    Uri server,
    Iterable<String?> identifiers,
    String? password,
  ) async {
    for (final String identifier in _passwordIdentifiers(identifiers)) {
      await _writeSavedPassword(server, identifier, password);
    }
  }

  Future<void> _writeSavedPassword(
    Uri server,
    String identifier,
    String? password,
  ) async {
    await store.writeSavedPassword(server, identifier, password);
    try {
      await store.unblockSavedPassword(server, identifier);
      _invalidatedSavedPasswords.remove((server, identifier));
    } on Object {
      // Autofill stays disabled until the block can be removed safely.
    }
  }

  Set<String> _passwordIdentifiers(Iterable<String?> identifiers) => <String>{
    for (final String? raw in identifiers)
      if (raw != null && raw.trim().isNotEmpty) raw.trim().toLowerCase(),
  };

  static AppDatabase _openDefaultDatabase(String name) =>
      AppDatabase.defaults(name: name);
}
