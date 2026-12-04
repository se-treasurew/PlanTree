import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../../domain/repositories/sync_backend.dart';
import '../../widgets/password_text_field.dart';
import 'account_sync_button.dart';
import 'account_sync_dialog_frame.dart';
import 'account_sync_feedback.dart';

/// Dialog allowing a signed-in user to change their password. On success, the
/// server revokes all sessions (including this device) and forces re-login.
class AccountChangePasswordDialog extends StatefulWidget {
  const AccountChangePasswordDialog({super.key, required this.controller});

  final AccountSyncController controller;

  @override
  State<AccountChangePasswordDialog> createState() =>
      _AccountChangePasswordDialogState();
}

class _AccountChangePasswordDialogState
    extends State<AccountChangePasswordDialog> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  bool _submitting = false;
  bool _passwordChanged = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting ||
        _passwordChanged ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.changePassword(
        currentPassword: _current.text,
        newPassword: _next.text,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _passwordChanged =
              error is SyncRemoteException && error.code == 'password_changed';
          _error = _passwordChanged
              ? accountPasswordChangeText(
                      widget.controller.state.passwordChange,
                    ) ??
                    accountSyncErrorText(error)
              : accountSyncErrorText(error);
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool editable = !_submitting && !_passwordChanged;
    return Form(
      key: _form,
      child: AccountSyncDialogFrame(
        title: '修改密码',
        actions: <Widget>[
          AccountSyncButton(
            label: _passwordChanged ? '关闭' : '取消',
            onTap: _submitting ? null : () => Navigator.of(context).pop(),
          ),
          AccountSyncButton(
            key: const ValueKey<String>('change_pw_submit'),
            label: _submitting ? '提交中…' : '确认修改',
            isPrimary: true,
            onTap: editable ? () => unawaited(_submit()) : null,
          ),
        ],
        children: <Widget>[
          Text(
            '修改密码后，包括本机在内的全部在线设备都将退出登录，需使用新密码重新登录。',
            style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
          if (_error != null)
            Text(
              _error!,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.semanticOverdue,
              ),
            ),
          PasswordTextField(
            fieldKey: const ValueKey<String>('change_pw_current'),
            toggleKey: const ValueKey<String>('change_pw_current_toggle'),
            controller: _current,
            enabled: editable,
            labelText: '当前密码',
            textInputAction: TextInputAction.next,
            validator: (String? v) =>
                v == null || v.isEmpty ? '请输入当前密码。' : null,
          ),
          PasswordTextField(
            fieldKey: const ValueKey<String>('change_pw_next'),
            toggleKey: const ValueKey<String>('change_pw_next_toggle'),
            controller: _next,
            enabled: editable,
            labelText: '新密码',
            helperText: '至少 8 位，包含字母、数字、符号中的至少两种',
            textInputAction: TextInputAction.next,
            validator: (String? v) {
              if (v == null || v.isEmpty) return '请输入新密码。';
              if (!isValidAccountPassword(v)) {
                return '密码至少 8 位，且须包含字母、数字、符号中的至少两种。';
              }
              if (v == _current.text) return '新密码不能与当前密码相同。';
              return null;
            },
          ),
          PasswordTextField(
            fieldKey: const ValueKey<String>('change_pw_confirm'),
            toggleKey: const ValueKey<String>('change_pw_confirm_toggle'),
            controller: _confirm,
            enabled: editable,
            labelText: '确认新密码',
            validator: (String? v) => v != _next.text ? '两次输入的新密码不一致。' : null,
            onFieldSubmitted: (_) => unawaited(_submit()),
          ),
        ],
      ),
    );
  }
}
