import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/sync_profile.dart';
import '../config/app_env.dart';

abstract interface class SyncCredentialVault {
  Future<String?> read(String key);

  Future<void> write(String key, String? token);
}

class SystemSyncCredentialVault implements SyncCredentialVault {
  const SystemSyncCredentialVault();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? token) => token == null
      ? _storage.delete(key: key)
      : _storage.write(key: key, value: token);
}

/// Stores account metadata and device identity. The refresh credential is
/// held by the OS vault, and access tokens are kept in memory by the transport.
class SyncProfileStore {
  const SyncProfileStore({
    required File metadata,
    required this.environment,
    this._vault = const SystemSyncCredentialVault(),
  }) : _file = metadata;

  static Future<SyncProfileStore> forEnvironment(
    AppEnvironment environment,
  ) async {
    const String filename = 'sync_profile.json';
    final File file;
    if (Platform.isWindows) {
      final String? appData = Platform.environment['APPDATA'];
      final String base = appData != null && appData.isNotEmpty
          ? appData
          : (await getApplicationSupportDirectory()).path;
      file =
          environment.sandboxPreferenceFile(
            filename,
            baseDirectory: Directory(base),
          ) ??
          File('$base\\PlanTree\\$filename');
    } else {
      final Directory base = await getApplicationSupportDirectory();
      file =
          environment.sandboxPreferenceFile(filename, baseDirectory: base) ??
          File('${base.path}${Platform.pathSeparator}$filename');
    }
    return SyncProfileStore(metadata: file, environment: environment);
  }

  final AppEnvironment environment;
  final File _file;
  final SyncCredentialVault _vault;

  Future<SyncProfile> loadOrCreate() async {
    if (!await _file.exists()) {
      final SyncProfile profile = SyncProfile(deviceId: const Uuid().v7());
      await save(profile);
      return profile;
    }
    try {
      return _parseProfile(await _file.readAsString());
    } on FormatException {
      // Preserve damaged profile metadata for diagnosis and recover cleanly
      // into offline mode so the Account & Sync UI stays accessible.
      await _quarantineDamagedFile();
      final SyncProfile fresh = SyncProfile(deviceId: const Uuid().v7());
      await save(fresh);
      return fresh;
    }
  }

  SyncProfile _parseProfile(String raw) {
    final Object? value = jsonDecode(raw);
    if (value is! Map<String, dynamic> ||
        value['version'] != 1 ||
        value['device_id'] is! String ||
        (value['device_id'] as String).isEmpty) {
      throw const FormatException('账号配置文件无法读取');
    }
    final Object? last = value['last_server'];
    final Object? lastUsername = value['last_username'];
    final Object? lastAllowHttp = value['last_allow_insecure_http'];
    final Object? rememberPassword = value['remember_password'];
    if (lastUsername != null && lastUsername is! String) {
      throw const FormatException('账号配置文件用户名格式错误');
    }
    if (lastAllowHttp != null && lastAllowHttp is! bool) {
      throw const FormatException('账号配置文件 HTTP 选项格式错误');
    }
    if (rememberPassword != null && rememberPassword is! bool) {
      throw const FormatException('账号配置文件记住密码选项格式错误');
    }
    final Object? saved = value['active_account'];
    SyncAccount? account;
    if (saved != null) {
      if (saved is! Map<String, dynamic> ||
          saved['server'] is! String ||
          saved['user_id'] is! String ||
          saved['username'] is! String ||
          (saved['user_id'] as String).isEmpty) {
        throw const FormatException('账号配置文件缺少账户标识');
      }
      final Object? allowHttp = saved['allow_insecure_http'];
      if (allowHttp != null && allowHttp is! bool) {
        throw const FormatException('账号配置文件 HTTP 选项格式错误');
      }
      final Object? savedEmail = saved['email'];
      if (savedEmail != null && savedEmail is! String) {
        throw const FormatException('账号配置文件邮箱格式错误');
      }
      account = SyncAccount(
        server: Uri.parse(saved['server'] as String),
        userId: saved['user_id'] as String,
        username: saved['username'] as String,
        email: savedEmail as String?,
        allowInsecureHttp: allowHttp == true,
      );
    }
    return SyncProfile(
      deviceId: value['device_id'] as String,
      activeAccount: account,
      lastServer: last is String ? Uri.parse(last) : null,
      lastUsername: lastUsername as String?,
      lastAllowInsecureHttp: lastAllowHttp == true,
      rememberPassword: rememberPassword == true,
    );
  }

  Future<void> _quarantineDamagedFile() async {
    try {
      final String stamp = DateTime.now().millisecondsSinceEpoch.toString();
      await _file.rename('${_file.path}.corrupt.$stamp');
    } on FileSystemException {
      // Fall through and let save() overwrite atomically.
    }
  }

  Future<void> save(SyncProfile profile) async {
    final SyncAccount? account = profile.activeAccount;
    final String content = jsonEncode(<String, Object?>{
      'version': 1,
      'device_id': profile.deviceId,
      'last_server': profile.lastServer?.toString(),
      if (profile.lastUsername != null && profile.lastUsername!.isNotEmpty)
        'last_username': profile.lastUsername,
      if (profile.lastAllowInsecureHttp) 'last_allow_insecure_http': true,
      if (profile.rememberPassword) 'remember_password': true,
      if (account != null)
        'active_account': <String, Object?>{
          'server': account.server.toString(),
          'user_id': account.userId,
          'username': account.username,
          if (account.email != null && account.email!.isNotEmpty)
            'email': account.email,
          if (account.allowInsecureHttp) 'allow_insecure_http': true,
        },
    });
    await _file.parent.create(recursive: true);
    final File draft = File('${_file.path}.writing');
    await draft.writeAsString(content, flush: true);
    await draft.rename(_file.path);
  }

  String databaseName(SyncAccount account) =>
      '${environment.databaseName}_u_${_digest(account).substring(0, 12)}';

  Future<String?> readRefresh(SyncAccount account) =>
      _vault.read(_credentialKey(account));

  Future<void> writeRefresh(SyncAccount account, String? token) =>
      _vault.write(_credentialKey(account), token);

  Future<String?> readSavedPassword(Uri server, String identifier) {
    final String trimmed = identifier.trim();
    if (trimmed.isEmpty) return Future<String?>.value(null);
    return _vault.read(_savedPasswordKey(server, trimmed));
  }

  Future<void> writeSavedPassword(
    Uri server,
    String identifier,
    String? password,
  ) {
    final String trimmed = identifier.trim();
    if (trimmed.isEmpty) return Future<void>.value();
    return _vault.write(_savedPasswordKey(server, trimmed), password);
  }

  /// Only the hash appears in the marker path. The credential remains in the
  /// secure vault while a failed removal is pending.
  Future<bool> isSavedPasswordBlocked(Uri server, String identifier) =>
      _blockedPasswordMarker(server, identifier).exists();

  Future<void> blockSavedPassword(Uri server, String identifier) async {
    await _blockedPasswordMarker(server, identifier).create(recursive: true);
  }

  Future<void> unblockSavedPassword(Uri server, String identifier) async {
    final File marker = _blockedPasswordMarker(server, identifier);
    if (await marker.exists()) await marker.delete();
  }

  File _blockedPasswordMarker(Uri server, String identifier) => File(
    '${_file.path}.blocked-passwords${Platform.pathSeparator}'
    '${_passwordDigest(server, identifier.trim())}',
  );

  String _credentialKey(SyncAccount account) =>
      'plantree.${environment.profile}.sync.${_digest(account)}';

  String _savedPasswordKey(Uri server, String identifier) =>
      'plantree.${environment.profile}.saved_pw.${_passwordDigest(server, identifier)}';

  String _digest(SyncAccount account) => sha256
      .convert(utf8.encode('${account.server}\u0000${account.userId}'))
      .toString();

  String _passwordDigest(Uri server, String identifier) => sha256
      .convert(utf8.encode('$server\u0000${identifier.toLowerCase()}'))
      .toString();
}
