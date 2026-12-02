import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/password_text_field.dart';
import 'account_sync_feedback.dart';
import 'email_code_fields.dart';

/// Username/email + password form fields and login/register mode switcher.
class AccountCredentialsFields extends StatelessWidget {
  const AccountCredentialsFields({
    super.key,
    required this.usernameController,
    required this.passwordController,
    required this.emailController,
    required this.emailCodeController,
    required this.busy,
    required this.readOnlyUsername,
    required this.showRegistration,
    required this.requiresEmail,
    required this.emailEnabled,
    required this.register,
    required this.onRegisterChanged,
    required this.onSendRegisterCode,
    required this.onError,
    required this.onSubmit,
    this.onForgotPassword,
  });

  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final TextEditingController emailController;
  final TextEditingController emailCodeController;
  final bool busy;
  final bool readOnlyUsername;
  final bool showRegistration;
  final bool requiresEmail;
  final bool emailEnabled;
  final bool register;
  final ValueChanged<bool> onRegisterChanged;
  final Future<void> Function(String email) onSendRegisterCode;
  final ValueChanged<String?> onError;
  final VoidCallback onSubmit;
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.space3,
      children: <Widget>[
        if (showRegistration)
          Wrap(
            spacing: tokens.space2,
            runSpacing: tokens.space2,
            children: <Widget>[
              LinearSurfaceButton(
                label: '登录账号',
                onTap: busy ? null : () => onRegisterChanged(false),
                isActive: !register,
              ),
              LinearSurfaceButton(
                label: '注册账号',
                onTap: busy ? null : () => onRegisterChanged(true),
                isActive: register,
              ),
            ],
          ),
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
        ),
        if (register && requiresEmail)
          emailEnabled
              ? EmailCodeFields(
                  emailController: emailController,
                  codeController: emailCodeController,
                  enabled: !busy,
                  onSendCode: onSendRegisterCode,
                  onError: onError,
                )
              : Container(
                  padding: EdgeInsets.all(tokens.space2),
                  decoration: BoxDecoration(
                    color: tokens.semanticOverdueBg,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    border: Border.all(
                      color: tokens.semanticOverdue,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Text(
                    '服务器已开启邮箱验证注册，但暂未配置 SMTP 邮件服务，请联系管理员在后台完成配置。',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.semanticOverdue,
                    ),
                  ),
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
        if (!register && onForgotPassword != null)
          Align(
            alignment: Alignment.centerRight,
            child: LinearSurfaceButton(
              key: const ValueKey<String>('account_sync_forgot_password'),
              label: '忘记密码？',
              compact: true,
              onTap: busy ? null : onForgotPassword,
            ),
          ),
      ],
    );
  }
}
