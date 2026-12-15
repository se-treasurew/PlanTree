import '../../domain/models/sync_session.dart';
import '../../domain/repositories/sync_backend.dart';
import 'sync_http_transport.dart';

export '../../domain/models/sync_session.dart';

/// A transport bound to one server and, when restored, one account.
///
/// Access tokens live in memory. The session owner supplies the secure storage
/// callback for refresh tokens. Sync requests never redirect to another origin.
class HttpSyncClient implements SyncRemote {
  HttpSyncClient({
    required Uri serverUri,
    bool allowInsecureLocal = false,
    bool allowInsecureHttp = false,
    String? initialRefreshToken,
    this.expectedUserId,
    this._replaceRefreshToken,
    Duration requestTimeout = const Duration(seconds: 15),
    Duration eventIdleTimeout = const Duration(seconds: 60),
  }) : _transport = SyncHttpTransport(
         normalizeServerUri(
           serverUri,
           allowInsecureLocal: allowInsecureLocal,
           allowInsecureHttp: allowInsecureHttp,
         ),
         requestTimeout,
         eventIdleTimeout,
       ),
       _refreshToken = initialRefreshToken;

  static Uri normalizeServerUri(
    Uri input, {
    bool allowInsecureLocal = false,
    bool allowInsecureHttp = false,
  }) => SyncHttpTransport.normalizeServerUri(
    input,
    allowInsecureLocal: allowInsecureLocal,
    allowInsecureHttp: allowInsecureHttp,
  );

  Uri get serverUri => _transport.server;

  /// Separate immutable routing. Auth always stays on v1, even for V3.
  PlanningRemote get planning => _PlanningHttpClient(this);

  final String? expectedUserId;
  final SyncHttpTransport _transport;
  final Future<void> Function(String? refreshToken)? _replaceRefreshToken;
  String? _accessToken;
  String? _refreshToken;
  SyncSession? _session;
  _IssuedSession? _pendingCredentials;
  Future<SyncSession>? _refreshInFlight;
  Future<void> _credentialWrites = Future<void>.value();
  bool _enteringAccount = false;
  bool _leavingAccount = false;
  bool _disposed = false;
  int _sessionGeneration = 0;

  Future<SyncServerHealth> health() async {
    final SyncJson body = await _transport.requestObject('GET', 'health');
    final Object? capabilities = body['capabilities'];
    if (body['status'] != 'ok' || capabilities is! SyncJson) {
      throw _invalidResponse;
    }
    return SyncServerHealth(
      serverVersion: _requiredText(body, 'server_version'),
      epoch: _requiredText(body, 'sync_epoch'),
      allowRegistration: _requiredBool(capabilities, 'allow_registration'),
      requireEmailVerification: _requiredBool(
        capabilities,
        'require_email_verification',
      ),
      emailEnabled: capabilities['email_enabled'] == true,
      taskColorsSupported: capabilities['task_colors'] == true,
    );
  }

  Future<void> sendEmailCode({
    required String email,
    required String purpose,
  }) async {
    await _transport.requestObject(
      'POST',
      'auth/email-code',
      payload: <String, Object?>{'email': email, 'purpose': purpose},
    );
  }

  Future<void> resetPasswordByEmail({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    await _transport.requestObject(
      'POST',
      'auth/reset-password',
      payload: <String, Object?>{
        'email': email,
        'code': code,
        'new_password': newPassword,
      },
    );
  }

  Future<void> sendBindEmailCode(String email) async {
    await _withAccess(
      (String token) => _transport.requestObject(
        'POST',
        'auth/bind-email/code',
        accessToken: token,
        payload: <String, Object?>{'email': email},
      ),
    );
  }

  Future<SyncUser> bindEmail({
    required String email,
    required String code,
    required String currentPassword,
  }) async {
    final SyncJson body = await _withAccess(
      (String token) => _transport.requestObject(
        'POST',
        'auth/bind-email',
        accessToken: token,
        payload: <String, Object?>{
          'email': email,
          'code': code,
          'current_password': currentPassword,
        },
      ),
    );
    return _decodeUser(body);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _withAccess(
      (String token) => _transport.requestObject(
        'POST',
        'auth/change-password',
        accessToken: token,
        payload: <String, Object?>{
          'current_password': currentPassword,
          'new_password': newPassword,
        },
      ),
    );
  }

  Future<SyncSession> login({
    required String username,
    required String password,
    required String deviceId,
    required String deviceName,
  }) => _signIn(
    'login',
    username: username,
    identifier: username,
    password: password,
    deviceId: deviceId,
    deviceName: deviceName,
  );

  Future<SyncSession> register({
    required String username,
    required String password,
    required String deviceId,
    required String deviceName,
    String? email,
    String? emailCode,
  }) => _signIn(
    'register',
    username: username,
    email: email,
    emailCode: emailCode,
    password: password,
    deviceId: deviceId,
    deviceName: deviceName,
  );

  Future<SyncSession> _signIn(
    String endpoint, {
    required String username,
    String? identifier,
    String? email,
    String? emailCode,
    required String password,
    required String deviceId,
    required String deviceName,
  }) async {
    _checkGeneration(_sessionGeneration);
    if (_enteringAccount ||
        _leavingAccount ||
        _refreshToken != null ||
        _pendingCredentials != null) {
      throw const SyncRemoteException('session_busy', '请完成当前账号操作后重试。');
    }
    _enteringAccount = true;
    final int generation = ++_sessionGeneration;
    try {
      final SyncJson body = await _transport.requestObject(
        'POST',
        'auth/$endpoint',
        payload: <String, Object?>{
          'username': username,
          if (identifier != null && identifier.isNotEmpty)
            'identifier': identifier,
          if (email != null && email.isNotEmpty) 'email': email,
          if (emailCode != null && emailCode.isNotEmpty)
            'email_code': emailCode,
          'password': password,
          'device_id': deviceId,
          'device_name': deviceName,
        },
      );
      return await _applyIssuedSession(
        _IssuedSession.fromJson(body),
        generation,
      );
    } finally {
      _enteringAccount = false;
    }
  }

  Future<SyncSession> refresh() {
    _checkGeneration(_sessionGeneration);
    if (_leavingAccount || _enteringAccount) {
      return Future<SyncSession>.error(
        const SyncRemoteException('session_busy', '请完成当前账号操作后重试。'),
      );
    }
    return _refreshInFlight ??= _refreshSession(_sessionGeneration)
        .whenComplete(() => _refreshInFlight = null);
  }

  Future<SyncSession> _refreshSession(int generation) async {
    final _IssuedSession? pending = _pendingCredentials;
    if (pending != null) return _applyIssuedSession(pending, generation);
    final String? token = _refreshToken;
    if (token == null) throw _signInRequired;
    final _IssuedSession issued;
    try {
      issued = await _requestRefresh(token);
    } on SyncRemoteException catch (error) {
      _checkGeneration(generation);
      if (error.status != 401) rethrow;
      _clearMemory();
      await _saveCredentials(null, generation);
      throw _signInRequired;
    }
    return _applyIssuedSession(issued, generation);
  }

  Future<_IssuedSession> _requestRefresh(String token) async =>
      _IssuedSession.fromJson(
        await _transport.requestObject(
          'POST',
          'auth/refresh',
          payload: <String, Object?>{'refresh_token': token},
        ),
      );

  Future<SyncSession> _applyIssuedSession(
    _IssuedSession issued,
    int generation,
  ) async {
    _checkGeneration(generation);
    final String? expected = expectedUserId ?? _session?.user.id;
    if (expected != null && expected != issued.session.user.id) {
      _clearMemory();
      await _saveCredentials(null, generation);
      throw const SyncRemoteException('account_mismatch', '同步服务器返回了不同的账号。');
    }
    _pendingCredentials = issued;
    await _saveCredentials(issued.refreshToken, generation);
    _pendingCredentials = null;
    _session = issued.session;
    _accessToken = issued.accessToken;
    _refreshToken = issued.refreshToken;
    return issued.session;
  }

  Future<void> _saveCredentials(String? token, int generation) async {
    final Future<void> write = _credentialWrites.then<void>((_) async {
      _checkGeneration(generation);
      await _replaceRefreshToken?.call(token);
    });
    _credentialWrites = write.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    try {
      await write;
    } catch (_) {
      _checkGeneration(generation);
      throw const SyncRemoteException(
        'credential_storage_failed',
        '无法保存同步登录凭据。',
      );
    }
    _checkGeneration(generation);
  }

  Future<SyncUser> me() async {
    final SyncJson body = await _withAccess(
      (String token) =>
          _transport.requestObject('GET', 'auth/me', accessToken: token),
    );
    final SyncUser user = _decodeUser(body);
    final String? expected = expectedUserId ?? _session?.user.id;
    if (expected != null && expected != user.id) {
      throw const SyncRemoteException('account_mismatch', '同步服务器返回了不同的账号。');
    }
    return user;
  }

  /// Clears local credentials before attempting remote revocation.
  Future<void> logout() async {
    _checkGeneration(_sessionGeneration);
    if (_leavingAccount) {
      throw const SyncRemoteException('session_busy', '正在退出同步账号。');
    }
    _leavingAccount = true;
    final String? access = _pendingCredentials?.accessToken ?? _accessToken;
    final String? refreshToken =
        _pendingCredentials?.refreshToken ?? _refreshToken;
    final int generation = ++_sessionGeneration;
    _clearMemory();
    try {
      await _saveCredentials(null, generation);
      if (access != null) {
        try {
          await _revoke(access);
          return;
        } on SyncRemoteException catch (error) {
          if (error.status != 401) rethrow;
        }
      }
      if (refreshToken == null) return;
      try {
        final _IssuedSession issued = await _requestRefresh(refreshToken);
        _checkGeneration(generation);
        await _revoke(issued.accessToken);
      } on SyncRemoteException catch (error) {
        if (error.status != 401) rethrow;
      }
    } finally {
      _leavingAccount = false;
    }
  }

  Future<void> _revoke(String accessToken) async {
    await _transport.requestObject(
      'POST',
      'auth/logout',
      accessToken: accessToken,
    );
  }

  @override
  Future<SyncJson> push(SyncJson request) => _withAccess(
    (String token) => _transport.requestObject(
      'POST',
      'sync/push',
      accessToken: token,
      payload: request,
    ),
  );

  @override
  Future<SyncJson> pull(String? epoch, int since, {int limit = 100}) =>
      _withAccess(
        (String token) => _transport.requestObject(
          'GET',
          'sync/pull',
          query: <String, String>{
            'epoch': ?epoch,
            'since_seq': '$since',
            'limit': '$limit',
          },
          accessToken: token,
        ),
      );

  @override
  Stream<int> subscribe() => _subscribe(planning: false);

  Stream<int> _subscribe({required bool planning}) async* {
    final int generation = _sessionGeneration;
    final Stream<int> stream = await _withAccess(
      (token) => _transport.events(token, planning: planning),
    );
    await for (final int sequence in stream) {
      if (_disposed || generation != _sessionGeneration) return;
      yield sequence;
    }
  }

  Future<T> _withAccess<T>(Future<T> Function(String) request) async {
    final int generation = _sessionGeneration;
    _checkGeneration(generation);
    final DateTime? expiry = _session?.accessExpiresAt;
    if (_accessToken == null ||
        _pendingCredentials != null ||
        (expiry != null && !expiry.isAfter(DateTime.now()))) {
      await refresh();
    }
    _checkGeneration(generation);
    final String usedToken = _accessToken ?? (throw _signInRequired);
    try {
      final T value = await request(usedToken);
      _checkGeneration(generation);
      return value;
    } on SyncRemoteException catch (error) {
      if (error.status != 401) rethrow;
      _checkGeneration(generation);
      if (_accessToken == usedToken) await refresh();
      _checkGeneration(generation);
      final String retryToken = _accessToken ?? (throw _signInRequired);
      final T value = await request(retryToken);
      _checkGeneration(generation);
      return value;
    }
  }

  void _checkGeneration(int generation) {
    if (_disposed) {
      throw const SyncRemoteException('transport_closed', '同步连接已关闭。');
    }
    if (generation != _sessionGeneration) {
      throw const SyncRemoteException('session_changed', '同步账号已切换。');
    }
  }

  void _clearMemory() {
    _accessToken = null;
    _refreshToken = null;
    _pendingCredentials = null;
    _session = null;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _clearMemory();
    _transport.dispose();
  }
}

class _PlanningHttpClient implements PlanningRemote {
  const _PlanningHttpClient(this.auth);
  final HttpSyncClient auth;

  Future<SyncJson> _call(
    String method,
    String endpoint, {
    SyncJson? body,
    Map<String, String>? query,
  }) => auth._withAccess(
    (token) => auth._transport.requestObject(
      method,
      'sync/$endpoint',
      payload: body,
      query: query,
      accessToken: token,
      planning: true,
    ),
  );

  @override
  Future<SyncJson> status() => _call('GET', 'status');
  @override
  Future<SyncJson> upgrade(SyncJson confirmation) =>
      _call('POST', 'upgrade', body: confirmation);
  @override
  Future<SyncJson> push(SyncJson request) =>
      _call('POST', 'push', body: request);
  @override
  Future<SyncJson> pull(String? epoch, int since, {int limit = 100}) => _call(
    'GET',
    'pull',
    query: {'epoch': ?epoch, 'since_seq': '$since', 'limit': '$limit'},
  );
  @override
  Stream<int> subscribe() => auth._subscribe(planning: true);
  @override
  void dispose() => auth.dispose();
}

class _IssuedSession {
  const _IssuedSession(this.session, this.accessToken, this.refreshToken);

  factory _IssuedSession.fromJson(SyncJson json) {
    final Object? user = json['user'];
    final Object? expires = json['expires_in'];
    if (user is! SyncJson || expires is! int || expires <= 0 || expires > 900) {
      throw _invalidResponse;
    }
    return _IssuedSession(
      SyncSession(
        user: _decodeUser(user),
        accessExpiresAt: DateTime.now().toUtc().add(Duration(seconds: expires)),
      ),
      _readToken(json, 'access_token'),
      _readToken(json, 'refresh_token'),
    );
  }

  final SyncSession session;
  final String accessToken;
  final String refreshToken;
}

const SyncRemoteException _invalidResponse = SyncRemoteException(
  'invalid_response',
  '同步服务器返回了无效的响应。',
);
const SyncRemoteException _signInRequired = SyncRemoteException(
  'sign_in_required',
  '登录已失效，请重新登录。',
  401,
);

SyncUser _decodeUser(SyncJson body) {
  final Object? email = body['email'];
  if (email != null && email is! String) throw _invalidResponse;
  return SyncUser(
    id: _requiredText(body, 'id'),
    username: _requiredText(body, 'username'),
    email: email as String?,
  );
}

String _requiredText(SyncJson body, String key) {
  final Object? value = body[key];
  if (value is String && value.isNotEmpty) return value;
  throw _invalidResponse;
}

bool _requiredBool(SyncJson body, String key) {
  final Object? value = body[key];
  if (value is bool) return value;
  throw _invalidResponse;
}

String _readToken(SyncJson body, String key) {
  final String value = _requiredText(body, key);
  if (value.length <= 2048 && RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(value)) {
    return value;
  }
  throw _invalidResponse;
}
