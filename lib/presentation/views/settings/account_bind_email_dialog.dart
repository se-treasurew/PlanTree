import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/password_text_field.dart';
import 'account_sync_dialog_frame.dart';
import 'account_sync_feedback.dart';
import 'email_code_fields.dart';

/// Allows a legacy username-only account to verify and bind an email address.
class AccountBindEmailDialog extends StatefulWidget {
  const AccountBindEmailDialog({super.key, required this.controller});

  final AccountSyncController controller;

  @override
  State<AccountBindEmailDialog> createState() => _AccountBindEmailDialogState();
}

class _AccountBindEmailDialogState extends State<AccountBindEmailDialog> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.bindEmail(
        email: _email.text.trim(),
        code: _code.text.trim(),
        currentPassword: _password.text,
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
        title: '绑定邮箱',
        actions: <Widget>[
          LinearSurfaceButton(
            label: '取消',
            onTap: _submitting ? null : () => Navigator.of(context).pop(),
          ),
          LinearSurfaceButton(
            key: const ValueKey<String>('bind_email_submit'),
            label: _submitting ? '绑定中…' : '确认绑定',
            isPrimary: true,
            onTap: _submitting ? null : () => unawaited(_submit()),
          ),
        ],
        children: <Widget>[
          Text(
            '绑定邮箱后，可使用该邮箱登录账号或通过邮箱验证码找回密码。',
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
            onSendCode: widget.controller.sendBindEmailCode,
            onError: (String? msg) => setState(() => _error = msg),
          ),
          PasswordTextField(
            fieldKey: const ValueKey<String>('bind_email_password'),
            toggleKey: const ValueKey<String>('bind_email_password_toggle'),
            controller: _password,
            enabled: !_submitting,
            labelText: '当前密码（安全确认）',
            validator: (String? v) => v == null || v.isEmpty ? '请输入当前密码。' : null,
            onFieldSubmitted: (_) => unawaited(_submit()),
          ),
        ],
      ),
    );
  }
}
