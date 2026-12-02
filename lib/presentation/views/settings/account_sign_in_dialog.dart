import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/sync_profile.dart';
import '../../../domain/models/sync_session.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_sync_dialog_frame.dart';
import 'account_sync_feedback.dart';

typedef AccountSignIn = ({
  Uri server,
  String username,
  String password,
  bool register,
});

class AccountSignInDialog extends StatefulWidget {
  const AccountSignInDialog({
    super.key,
    required this.controller,
    this.account,
  });

  final AccountSyncController controller;
  final SyncAccount? account;

  @override
  State<AccountSignInDialog> createState() => _AccountSignInDialogState();
}

class _AccountSignInDialogState extends State<AccountSignInDialog> {
  late final TextEditingController _server = TextEditingController(
    text: (widget.account?.server ?? widget.controller.defaultServer)
        ?.toString(),
  );
  late final TextEditingController _username = TextEditingController(
    text: widget.account?.username,
  );
  final TextEditingController _password = TextEditingController();
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  SyncServerHealth? _health;
  String? _error;
  bool _register = false;
  bool _checking = false;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Uri? get _address => parseAccountServerAddress(_server.text);

  Future<void> _check() async {
    if (_checking) return;
    final Uri? address = _address;
    if (address == null) {
      setState(() => _error = '请输入完整的 HTTPS 服务器地址。');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final SyncServerHealth health = await widget.controller.checkServer(
        address,
      );
      if (!mounted) return;
      setState(() {
        _health = health;
        if (!health.allowRegistration || health.requireEmailVerification) {
          _register = false;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _health = null;
        _error = accountSyncErrorText(error);
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _submit() {
    final Uri? address = _address;
    if (address == null ||
        _checking ||
        _health == null ||
        !(_form.currentState?.validate() ?? false)) {
      return;
    }
    Navigator.of(context).pop<AccountSignIn>((
      server: address,
      username: _username.text.trim(),
      password: _password.text,
      register: _register,
    ));
  }

  String? _validateUsername(String? value) {
    if (!RegExp(r'^[a-zA-Z0-9_]{3,32}$').hasMatch(value?.trim() ?? '')) {
      return '请输入 3–32 位字母、数字或下划线。';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final SyncServerHealth? health = _health;
    final bool showRegistration =
        health?.allowRegistration == true && widget.account == null;
    final bool requiresEmail = health?.requireEmailVerification == true;
    return Form(
      key: _form,
      child: AccountSyncDialogFrame(
        title: widget.account != null ? '重新登录同步账号' : '连接同步服务器',
        actions: <Widget>[
          LinearSurfaceButton(
            label: '取消',
            onTap: () => Navigator.of(context).pop(),
          ),
          LinearSurfaceButton(
            key: const ValueKey<String>('account_sync_continue'),
            label: widget.account == null ? '继续' : '重新登录',
            isPrimary: true,
            onTap: health == null || _checking ? null : _submit,
          ),
        ],
        children: <Widget>[
          TextFormField(
            key: const ValueKey<String>('account_sync_server'),
            controller: _server,
            enabled: !_checking,
            readOnly: widget.account != null,
            decoration: const InputDecoration(
              labelText: '服务器地址',
              hintText: 'https://plan.example.com',
            ),
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {
              _health = null;
              _error = null;
              _register = false;
            }),
            onFieldSubmitted: (_) => unawaited(_check()),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.space3,
            runSpacing: tokens.space1,
            children: <Widget>[
              LinearSurfaceButton(
                key: const ValueKey<String>('account_sync_check_server'),
                label: _checking ? '检测中…' : '检测服务器',
                onTap: _checking ? null : () => unawaited(_check()),
              ),
              if (health != null)
                Text(
                  health.allowRegistration ? '连接正常 · 已开放注册' : '连接正常 · 注册关闭',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.semanticDone,
                  ),
                ),
            ],
          ),
          if (_error != null)
            Text(
              _error!,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.semanticOverdue,
              ),
            ),
          if (showRegistration)
            Wrap(
              spacing: tokens.space2,
              runSpacing: tokens.space2,
              children: <Widget>[
                LinearSurfaceButton(
                  label: '登录账号',
                  onTap: () => setState(() => _register = false),
                  isActive: !_register,
                ),
                LinearSurfaceButton(
                  label: '注册账号',
                  onTap: requiresEmail
                      ? null
                      : () => setState(() => _register = true),
                  isActive: _register,
                ),
              ],
            ),
          if (requiresEmail && showRegistration) const _ReservedEmailField(),
          TextFormField(
            key: const ValueKey<String>('account_sync_username'),
            controller: _username,
            readOnly: widget.account != null,
            decoration: const InputDecoration(labelText: '用户名'),
            autofillHints: const <String>[AutofillHints.username],
            validator: _validateUsername,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
          ),
          TextFormField(
            key: const ValueKey<String>('account_sync_password'),
            controller: _password,
            decoration: const InputDecoration(labelText: '密码'),
            obscureText: true,
            autofillHints: <String>[
              _register ? AutofillHints.newPassword : AutofillHints.password,
            ],
            autocorrect: false,
            enableSuggestions: false,
            validator: (String? value) =>
                value == null || value.isEmpty ? '请输入密码。' : null,
            onFieldSubmitted: (_) => _submit(),
          ),
        ],
      ),
    );
  }
}

class _ReservedEmailField extends StatelessWidget {
  const _ReservedEmailField();

  @override
  Widget build(BuildContext context) => const TextField(
    enabled: false,
    decoration: InputDecoration(
      labelText: '邮箱',
      helperText: '服务器要求邮箱验证，请先由管理员创建账号。',
    ),
  );
}
