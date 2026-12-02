import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/password_text_field.dart';
import 'account_sync_dialog_frame.dart';
import 'account_sync_feedback.dart';
import 'email_code_fields.dart';

/// Shows the email-based password reset dialog and returns `true` on success.
Future<bool?> showAccountResetPasswordDialog(
  BuildContext context, {
  required AccountSyncController controller,
  required Uri server,
  required bool allowInsecureHttp,
}) => showDialog<bool>(
  context: context,
  builder: (_) => AccountResetPasswordDialog(
    controller: controller,
    server: server,
    allowInsecureHttp: allowInsecureHttp,
  ),
);

/// Password reset via verified email code when the user forgets their password.
class AccountResetPasswordDialog extends StatefulWidget {
  const AccountResetPasswordDialog({
    super.key,
    required this.controller,
    required this.server,
    required this.allowInsecureHttp,
  });

  final AccountSyncController controller;
  final Uri server;
  final bool allowInsecureHttp;

  @override
  State<AccountResetPasswordDialog> createState() =>
      _AccountResetPasswordDialogState();
}

class _AccountResetPasswordDialogState
    extends State<AccountResetPasswordDialog> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.resetPasswordByEmail(
        server: widget.server,
        email: _email.text.trim(),
        code: _code.text.trim(),
        newPassword: _next.text,
        allowInsecureHttp: widget.allowInsecureHttp,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = accountSyncErrorText(error));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Form(
      key: _form,
      child: AccountSyncDialogFrame(
        title: '通过邮箱重置密码',
        actions: <Widget>[
          LinearSurfaceButton(
            label: '取消',
            onTap: _submitting ? null : () => Navigator.of(context).pop(),
          ),
          LinearSurfaceButton(
            key: const ValueKey<String>('reset_pw_submit'),
            label: _submitting ? '重置中…' : '确认重置',
            isPrimary: true,
            onTap: _submitting ? null : () => unawaited(_submit()),
          ),
        ],
        children: <Widget>[
          Text(
            '重置成功后，该账号所有在线设备都会退出登录。',
            style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
          if (_error != null)
            Text(
              _error!,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.semanticOverdue,
              ),
            ),
          EmailCodeFields(
            emailController: _email,
            codeController: _code,
            enabled: !_submitting,
            emailLabel: '已绑定邮箱',
            onSendCode: (String email) => widget.controller.sendEmailCode(
              server: widget.server,
              email: email,
              purpose: 'reset_password',
              allowInsecureHttp: widget.allowInsecureHttp,
            ),
            onError: (String? msg) => setState(() => _error = msg),
          ),
          PasswordTextField(
            fieldKey: const ValueKey<String>('reset_pw_next'),
            toggleKey: const ValueKey<String>('reset_pw_next_toggle'),
            controller: _next,
            enabled: !_submitting,
            labelText: '新密码',
            helperText: '至少 8 位，包含字母、数字、符号中的至少两种',
            textInputAction: TextInputAction.next,
            validator: (String? v) {
              if (v == null || v.isEmpty) return '请输入新密码。';
              if (!isValidAccountPassword(v)) {
                return '密码至少 8 位，且须包含字母、数字、符号中的至少两种。';
              }
              return null;
            },
          ),
          PasswordTextField(
            fieldKey: const ValueKey<String>('reset_pw_confirm'),
            toggleKey: const ValueKey<String>('reset_pw_confirm_toggle'),
            controller: _confirm,
            enabled: !_submitting,
            labelText: '确认新密码',
            validator: (String? v) => v != _next.text ? '两次输入的新密码不一致。' : null,
            onFieldSubmitted: (_) => unawaited(_submit()),
          ),
        ],
      ),
    );
  }
}
