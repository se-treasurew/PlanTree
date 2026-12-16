import 'dart:convert';

import '../../../domain/models/domain_exception.dart';
import '../../../domain/models/sync_profile.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../../domain/repositories/sync_backend.dart';
import '../../../domain/services/sync_engine.dart';

final RegExp _letterPattern = RegExp(r'\p{L}', unicode: true);
final RegExp _digitPattern = RegExp(r'\p{Nd}', unicode: true);
final RegExp _symbolPattern = RegExp(r'[\p{P}\p{S}]', unicode: true);
final RegExp _usernamePattern = RegExp(r'^[a-zA-Z0-9_]{3,32}$');

bool isValidAccountUsername(String value) =>
    _usernamePattern.hasMatch(value.trim());

bool isValidAccountEmail(String value) {
  final String trimmed = value.trim();
  if (trimmed.isEmpty || trimmed.length > 254 || trimmed.contains(' ')) {
    return false;
  }
  final int at = trimmed.lastIndexOf('@');
  if (at <= 0 || at >= trimmed.length - 1 || trimmed.indexOf('@') != at) {
    return false;
  }
  final String domain = trimmed.substring(at + 1);
  return domain.contains('.') &&
      !domain.startsWith('.') &&
      !domain.endsWith('.') &&
      !domain.contains('..');
}

bool isValidLoginIdentifier(String value) {
  final String trimmed = value.trim();
  return trimmed.contains('@')
      ? isValidAccountEmail(trimmed)
      : isValidAccountUsername(trimmed);
}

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

const String _passwordChangedSignIn = '密码已修改，请使用新密码重新登录或切回离线。';

String? accountPasswordChangeText(AccountPasswordChange? change) =>
    switch (change) {
      AccountPasswordChange.requiresSignIn => _passwordChangedSignIn,
      AccountPasswordChange.signedOut => '密码已修改，所有设备均已退出登录，请使用新密码重新登录。',
      AccountPasswordChange.signedOutWithCredentialWarning =>
        '密码已修改并切回离线，部分已保存凭据暂时无法清除。请使用新密码重新登录。',
      null => null,
    };

String accountSyncErrorText(Object error) {
  if (error is TaskNotFoundException) return '任务已删除，可以复制保留的副本。';
  if (error is DomainValidationException) return error.message;
  if (error is FormatException || error is ArgumentError) {
    return '请检查服务器地址和输入格式。';
  }
  if (error is! SyncRemoteException) return '操作未完成，请稍后重试。';
  return switch (error.code) {
    'preview_only' => '独立验收包仅可使用本机测试服务 http://127.0.0.1:18105。',
    'unauthorized' ||
    'sign_in_required' ||
    'reauthentication_required' => '登录已失效或凭据有误，请检查账号和密码。',
    'invalid_current_password' => '当前密码不正确，请重新输入。',
    'password_changed' => _passwordChangedSignIn,
    'same_password' => '新密码不能与当前密码相同。',
    'username_taken' => '此用户名已被使用。',
    'email_taken' => '该邮箱已被其他账号使用。',
    'email_already_bound' => '该账号已绑定邮箱。',
    'email_required' => '请先填写邮箱并完成验证码校验。',
    'invalid_code' => '邮箱验证码无效或已过期，请重新获取。',
    'code_cooldown' => '验证码发送过于频繁，请 60 秒后重试。',
    'email_not_configured' => '服务器暂未配置邮件服务，请联系管理员。',
    'email_send_failed' => '验证码邮件发送失败，请稍后重试或联系管理员。',
    'invalid_credentials' => '账号或密码格式有误（密码至少 8 位，含字母/数字/符号中至少两种），或凭据无效。',
    'registration_disabled' => '该服务器未开放注册，请联系管理员。',
    'timeout' => '连接同步服务器超时，请检查网络后重试。',
    'network' || 'network_error' => '无法连接同步服务器，请检查网络和地址。',
    'redirect_not_allowed' => '服务器地址发生重定向，请填写最终地址。',
    'rate_limited' => '请求过于频繁，请稍后重试。',
    'account_mismatch' => '该账号与本机缓存的账号身份不一致。',
    'task_colors_unsupported' => '服务器暂不支持任务色标，请升级服务端后再合并离线任务。',
    'planning_import_unsupported' => '旧版合并无法保留完整的规划记录。请选择只使用账号数据，离线库将保留在本机。',
    'planning_unavailable' => '当前服务器不支持双树同步。请先更新服务器，现有数据不会改变。',
    'legacy_pending' => '本机还有旧版待发修改，请先点「立即同步」，同步完成后重新核对。',
    'sync_cursor_changed' => '备份与服务器进度已不同。请先点「立即同步」，再重新核对。',
    'sync_protocol_mismatch' => '账号与本机的同步版本不同，请核对账号。待发修改已保留。',
    'sync_reset_required' => '服务器数据已恢复，请先核对并备份本机修改。',
    'confirmation_required' => '请先导出备份，并确认其他设备已同步。',
    _ => '同步操作未完成，请稍后重试。',
  };
}

String accountSummaryDescription(SyncAccount account) {
  final String serverText = needsInsecureHttpConsent(account.server)
      ? '${account.server}（明文 HTTP）'
      : account.server.toString();
  final String emailText = account.email != null && account.email!.isNotEmpty
      ? '邮箱：${account.email}'
      : '未绑定邮箱';
  return '$serverText · $emailText';
}

String accountSyncPhaseLabel(SyncStatus sync) => switch (sync.phase) {
  SyncPhase.offline => '连接中断，修改已本地保存',
  SyncPhase.pending => '等待同步',
  SyncPhase.syncing => '正在同步',
  SyncPhase.synced => '已同步',
  SyncPhase.needsAttention => '同步需要处理',
};

String? accountSyncStatusDescription(AccountSyncState state) {
  final List<String> details = <String>[
    if (state.sync.taskColorsUpgradeRequired)
      '服务器版本不支持当前工作区的任务色标。已保留本地数据，升级服务端后可继续同步。'
    else if (state.taskColorsSupported == false)
      '升级同步服务后可编辑任务色标。',
    if (state.sync.phase == SyncPhase.needsAttention &&
        !state.sync.taskColorsUpgradeRequired &&
        state.passwordChange == null &&
        state.sync.error != null)
      switch (state.sync.error) {
        'sync_protocol_mismatch' => '同步版本不同，请在「双树与计划历史」核对。待发修改已保留。',
        'sync_reset_required' => '服务器数据已恢复，请在「双树与计划历史」核对并备份本机修改。',
        'planning_unavailable' => '当前服务不支持新版同步，待发修改已保留。',
        'account_mismatch' => '本机与服务器账号身份不一致，请重新登录。',
        'unauthorized' || 'sign_in_required' => '登录已失效，请重新登录。',
        _ => '部分修改需要处理，请检查同步状态后重试。',
      },
    if (state.sync.pending > 0) '待上传 ${state.sync.pending} 条',
  ];
  return details.isEmpty ? null : details.join('\n');
}
