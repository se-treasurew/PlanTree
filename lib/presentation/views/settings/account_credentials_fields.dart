import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/sync_session.dart';
import '../../widgets/password_text_field.dart';
import 'account_mode_segmented_bar.dart';
import 'account_sync_feedback.dart';
import 'email_code_fields.dart';

part 'account_credentials_feedback.dart';

/// Username/email + password section with inline section header, restrained
/// borderless forgot-password link, and capability-aware registration notices.
class AccountCredentialsFields extends StatelessWidget {
  const AccountCredentialsFields({
    super.key,
    required this.usernameController,
    required this.passwordController,
    required this.emailController,
    required this.emailCodeController,
    required this.busy,
    required this.checking,
    required this.readOnlyUsername,
    required this.register,
    required this.health,
    required this.rememberPassword,
    required this.onRememberPasswordChanged,
    required this.onSendRegisterCode,
    required this.onError,
    required this.onSubmit,
    this.onUsernameChanged,
    this.onForgotPassword,
  });

  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final TextEditingController emailController;
  final TextEditingController emailCodeController;
  final bool busy;
  final bool checking;
  final bool readOnlyUsername;
  final bool register;
  final SyncServerHealth? health;
  final bool rememberPassword;
  final ValueChanged<bool> onRememberPasswordChanged;
  final Future<void> Function(String email) onSendRegisterCode;
  final ValueChanged<String?> onError;
  final VoidCallback onSubmit;
  final VoidCallback? onUsernameChanged;
  final VoidCallback? onForgotPassword;

  String? _validateIdentifier(String? value) {
    final String text = value?.trim() ?? '';
    if (register) {
      return isValidAccountUsername(text) ? null : '请输入 3–32 位字母、数字或下划线。';
    }
    return isValidLoginIdentifier(text) ? null : '请输入有效的用户名（3–32 位）或邮箱地址。';
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return '请输入密码。';
    if (register && !isValidAccountPassword(value)) {
      return '密码至少 8 位，且须包含字母、数字、符号中的至少两种。';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool registrationClosed =
        register && health != null && !health!.allowRegistration;
    final bool waitingPolicy = register && health == null;
    final bool requiresEmail =
        register && health?.requireEmailVerification == true;
    final bool emailEnabled = health?.emailEnabled == true;
    final bool showInputs =
        !register || (health != null && health!.allowRegistration);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.space3,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                register ? '创建新账号' : '账号凭据',
                style: textTheme.labelMedium?.copyWith(
                  color: tokens.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (!register && onForgotPassword != null)
              _TextActionLink(
                key: const ValueKey<String>('account_sync_forgot_password'),
                label: '忘记密码？',
                enabled: !busy,
                onTap: onForgotPassword!,
              ),
          ],
        ),
        if (waitingPolicy)
          _StatusBox(
            text: checking ? '正在获取服务器注册策略…' : '请先填写服务器地址并点击「检测」，确认服务器是否开放注册。',
            isWarning: false,
          )
        else if (registrationClosed)
          const _StatusBox(
            text: '当前服务器未开放自助注册，请联系管理员在 /admin 后台开启或代为创建账号。',
            isWarning: true,
          ),
        if (showInputs) ...<Widget>[
          TextFormField(
            key: const ValueKey<String>('account_sync_username'),
            controller: usernameController,
            enabled: !busy,
            readOnly: readOnlyUsername,
            decoration: InputDecoration(
              labelText: register ? '用户名' : '用户名或邮箱',
              hintText: register ? '3–32 位字母、数字或下划线' : '输入用户名或已绑定邮箱',
            ),
            autofillHints: const <String>[AutofillHints.username],
            validator: _validateIdentifier,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: onUsernameChanged == null
                ? null
                : (_) => onUsernameChanged!(),
          ),
          if (requiresEmail)
            emailEnabled
                ? EmailCodeFields(
                    emailController: emailController,
                    codeController: emailCodeController,
                    enabled: !busy,
                    onSendCode: onSendRegisterCode,
                    onError: onError,
                  )
                : const _StatusBox(
                    text: '服务器已开启邮箱验证注册，但暂未配置 SMTP 邮件服务，请联系管理员在后台完成配置。',
                    isWarning: true,
                  ),
          PasswordTextField(
            fieldKey: const ValueKey<String>('account_sync_password'),
            toggleKey: const ValueKey<String>('account_sync_password_toggle'),
            controller: passwordController,
            enabled: !busy,
            labelText: '密码',
            helperText: register ? '至少 8 位，包含字母、数字、符号中的至少两种' : null,
            autofillHints: <String>[
              register ? AutofillHints.newPassword : AutofillHints.password,
            ],
            validator: _validatePassword,
            onFieldSubmitted: (_) => onSubmit(),
          ),
          AccountRememberPasswordRow(
            value: rememberPassword,
            enabled: !busy,
            onChanged: onRememberPasswordChanged,
          ),
        ],
      ],
    );
  }
}
