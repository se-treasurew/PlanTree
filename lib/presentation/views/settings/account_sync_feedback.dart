import '../../../domain/models/domain_exception.dart';
import '../../../domain/repositories/sync_backend.dart';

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
  if (error is FormatException || error is ArgumentError) {
    return '请检查服务器地址和输入格式。';
  }
  if (error is! SyncRemoteException) return '操作未完成，请稍后重试。';
  return switch (error.code) {
    'unauthorized' ||
    'sign_in_required' ||
    'reauthentication_required' => '登录已失效或凭据有误，请检查用户名和密码。',
    'username_taken' => '此用户名已被使用。',
    'invalid_credentials' => '请检查用户名和密码格式。',
    'registration_disabled' => '该服务器未开放注册，请联系管理员。',
    'timeout' => '连接同步服务器超时，请检查网络后重试。',
    'network' || 'network_error' => '无法连接同步服务器，请检查网络和地址。',
    'redirect_not_allowed' => '服务器地址发生重定向，请填写最终地址。',
    'rate_limited' => '请求过于频繁，请稍后重试。',
    'account_mismatch' => '该账号与本机缓存的账号身份不一致。',
    _ => '同步操作未完成，请稍后重试。',
  };
}
