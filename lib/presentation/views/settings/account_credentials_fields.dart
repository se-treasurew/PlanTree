import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_sync_feedback.dart';

/// Username/password form fields and optional login/register mode switcher for
/// [AccountSignInDialog].
class AccountCredentialsFields extends StatelessWidget {
  const AccountCredentialsFields({
    super.key,
    required this.usernameController,
    required this.passwordController,
    required this.busy,
    required this.readOnlyUsername,
    required this.showRegistration,
    required this.requiresEmail,
    required this.register,
    required this.onRegisterChanged,
    required this.onSubmit,
  });

  final TextEditingController usernameController;
  final TextEditingController passwordController;
  final bool busy;
  final bool readOnlyUsername;
  final bool showRegistration;
  final bool requiresEmail;
  final bool register;
  final ValueChanged<bool> onRegisterChanged;
  final VoidCallback onSubmit;

  String? _validateUsername(String? value) {
    if (!RegExp(r'^[a-zA-Z0-9_]{3,32}$').hasMatch(value?.trim() ?? '')) {
      return '请输入 3–32 位字母、数字或下划线。';
    }
    return null;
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
                onTap: busy || requiresEmail
                    ? null
                    : () => onRegisterChanged(true),
                isActive: register,
              ),
            ],
          ),
        if (requiresEmail && showRegistration)
          const TextField(
            enabled: false,
            decoration: InputDecoration(
              labelText: '邮箱',
              helperText: '服务器要求邮箱验证，请先由管理员创建账号。',
            ),
          ),
        TextFormField(
          key: const ValueKey<String>('account_sync_username'),
          controller: usernameController,
          enabled: !busy,
          readOnly: readOnlyUsername,
          decoration: const InputDecoration(labelText: '用户名'),
          autofillHints: const <String>[AutofillHints.username],
          validator: _validateUsername,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
        ),
        TextFormField(
          key: const ValueKey<String>('account_sync_password'),
          controller: passwordController,
          enabled: !busy,
          decoration: InputDecoration(
            labelText: '密码',
            helperText: register ? '至少 8 位，包含字母、数字、符号中的至少两种' : null,
          ),
          obscureText: true,
          autofillHints: <String>[
            register ? AutofillHints.newPassword : AutofillHints.password,
          ],
          autocorrect: false,
          enableSuggestions: false,
          validator: _validatePassword,
          onFieldSubmitted: (_) => onSubmit(),
        ),
      ],
    );
  }
}
