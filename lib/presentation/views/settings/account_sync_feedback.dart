import 'dart:convert';

import '../../../domain/models/domain_exception.dart';
import '../../../domain/repositories/sync_backend.dart';

final RegExp _letterPattern = RegExp(r'\p{L}', unicode: true);
final RegExp _digitPattern = RegExp(r'\p{Nd}', unicode: true);
final RegExp _symbolPattern = RegExp(r'[\p{P}\p{S}]', unicode: true);

bool isValidAccountPassword(String password) {
  if (password.runes.length < 8 || utf8.encode(password).length > 256) {
    return false;
  }
  for (final int rune in password.runes) {
    if (rune < 0x20 || rune == 0x7f || (rune >= 0x80 && rune <= 0x9f)) {
      return false;
    }
  }
  int categories = 0;
  if (_letterPattern.hasMatch(password)) categories++;
  if (_digitPattern.hasMatch(password)) categories++;
  if (_symbolPattern.hasMatch(password)) categories++;
  return categories >= 2;
}

bool isLoopbackServerUri(Uri uri) => const <String>{
  '127.0.0.1',
  '::1',
  'localhost',
}.contains(uri.host.toLowerCase());

bool needsInsecureHttpConsent(Uri uri) =>
    uri.scheme == 'http' && !isLoopbackServerUri(uri);

Uri? parseAccountServerAddress(String value) {
  final Uri? uri = Uri.tryParse(value.trim());
  if (uri == null ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  return uri;
}

String accountSyncErrorText(Object error) {
  if (error is TaskNotFoundException) return '任务已删除，可以复制保留的副本。';
  if (error is DomainValidationException) return error.message;
  if (error is FormatException || error is ArgumentError) {
    return '请检查服务器地址和输入格式。';
  }
  if (error is! SyncRemoteException) return '操作未完成，请稍后重试。';
  return switch (error.code) {
    'unauthorized' ||
    'sign_in_required' ||
    'reauthentication_required' => '登录已失效或凭据有误，请检查用户名和密码。',
    'username_taken' => '此用户名已被使用。',
    'invalid_credentials' => '用户名或密码格式有误（密码至少 8 位，含字母/数字/符号中至少两种），或凭据无效。',
    'registration_disabled' => '该服务器未开放注册，请联系管理员。',
    'timeout' => '连接同步服务器超时，请检查网络后重试。',
    'network' || 'network_error' => '无法连接同步服务器，请检查网络和地址。',
    'redirect_not_allowed' => '服务器地址发生重定向，请填写最终地址。',
    'rate_limited' => '请求过于频繁，请稍后重试。',
    'account_mismatch' => '该账号与本机缓存的账号身份不一致。',
    _ => '同步操作未完成，请稍后重试。',
  };
}
