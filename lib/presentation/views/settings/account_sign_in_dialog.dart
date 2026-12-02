import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/sync_profile.dart';
import '../../../domain/models/sync_session.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_credentials_fields.dart';
import 'account_import_selector.dart';
import 'account_sync_dialog_frame.dart';
import 'account_sync_feedback.dart';

class AccountSignInDialog extends StatefulWidget {
  const AccountSignInDialog({
    super.key,
    required this.controller,
    this.account,
    this.offlineTaskCount = 0,
  });

  final AccountSyncController controller;
  final SyncAccount? account;
  final int offlineTaskCount;

  @override
  State<AccountSignInDialog> createState() => _AccountSignInDialogState();
}

class _AccountSignInDialogState extends State<AccountSignInDialog> {
  late final TextEditingController _server = TextEditingController(
    text: (widget.account?.server ?? widget.controller.defaultServer)
        ?.toString(),
  );
  late final TextEditingController _username = TextEditingController(
    text: widget.account?.username ?? widget.controller.savedUsername,
  );
  final TextEditingController _password = TextEditingController();
  final GlobalKey<FormState> _form = GlobalKey<FormState>();

  late bool _allowInsecureHttp =
      widget.account?.allowInsecureHttp ??
      widget.controller.savedAllowInsecureHttp;
  late OfflineImportChoice _importChoice =
      widget.account == null && widget.offlineTaskCount > 0
      ? OfflineImportChoice.merge
      : OfflineImportChoice.accountOnly;
  SyncServerHealth? _health;
  String? _error;
  bool _register = false;
  bool _checking = false;
  bool _submitting = false;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Uri? get _address => parseAccountServerAddress(_server.text);

  bool get _busy => _checking || _submitting;

  Future<void> _check() async {
    if (_busy) return;
    final Uri? address = _address;
    if (address == null) {
      setState(() => _error = '请输入完整的服务器地址（如 https://plan.example.com）。');
      return;
    }
    if (needsInsecureHttpConsent(address) && !_allowInsecureHttp) {
      setState(() => _error = '请先勾选确认明文 HTTP 风险，再检测服务器。');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final SyncServerHealth health = await widget.controller.checkServer(
        address,
        allowInsecureHttp: _allowInsecureHttp,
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

  Future<void> _submit() async {
    final Uri? address = _address;
    if (address == null || _busy || _health == null) return;
    if (!(_form.currentState?.validate() ?? false)) return;
    if (needsInsecureHttpConsent(address) && !_allowInsecureHttp) {
      setState(() => _error = '请先勾选确认明文 HTTP 风险。');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.connect(
        server: address,
        username: _username.text.trim(),
        password: _password.text,
        register: _register,
        importChoice: widget.account == null && widget.offlineTaskCount > 0
            ? _importChoice
            : OfflineImportChoice.accountOnly,
        allowInsecureHttp: _allowInsecureHttp,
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
    final Uri? address = _address;
    final SyncServerHealth? health = _health;
    final bool needsHttpConsent =
        address != null && needsInsecureHttpConsent(address);
    final bool showRegistration =
        health?.allowRegistration == true && widget.account == null;
    final String submitLabel = _submitting
        ? '连接中…'
        : (widget.account != null ? '重新登录' : (_register ? '注册并同步' : '连接并同步'));
    return Form(
      key: _form,
      child: AccountSyncDialogFrame(
        title: widget.account != null ? '重新登录同步账号' : '连接同步服务器',
        actions: <Widget>[
          LinearSurfaceButton(
            label: '取消',
            onTap: _submitting ? null : () => Navigator.of(context).pop(),
          ),
          LinearSurfaceButton(
            key: const ValueKey<String>('account_sync_continue'),
            label: submitLabel,
            isPrimary: true,
            onTap: health == null || _busy ? null : () => unawaited(_submit()),
          ),
        ],
        children: <Widget>[
          TextFormField(
            key: const ValueKey<String>('account_sync_server'),
            controller: _server,
            enabled: !_busy,
            readOnly: widget.account != null,
            decoration: const InputDecoration(
              labelText: '服务器地址',
              hintText: 'https://plan.example.com 或 http://127.0.0.1:8080',
            ),
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autocorrect: false,
            enableSuggestions: false,
            onChanged: (_) => setState(() {
              _health = null;
              _error = null;
              _register = false;
              _allowInsecureHttp = false;
            }),
            onFieldSubmitted: (_) => unawaited(_check()),
          ),
          if (needsHttpConsent)
            InsecureHttpConsentBox(
              accepted: _allowInsecureHttp,
              enabled: !_busy && widget.account == null,
              onChanged: (bool next) => setState(() {
                _allowInsecureHttp = next;
                _health = null;
                _error = null;
              }),
            ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.space3,
            runSpacing: tokens.space1,
            children: <Widget>[
              LinearSurfaceButton(
                key: const ValueKey<String>('account_sync_check_server'),
                label: _checking ? '检测中…' : '检测服务器',
                onTap: _busy ? null : () => unawaited(_check()),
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
          AccountCredentialsFields(
            usernameController: _username,
            passwordController: _password,
            busy: _busy,
            readOnlyUsername: widget.account != null,
            showRegistration: showRegistration,
            requiresEmail: health?.requireEmailVerification == true,
            register: _register,
            onRegisterChanged: (bool next) => setState(() => _register = next),
            onSubmit: () => unawaited(_submit()),
          ),
          if (widget.account == null &&
              widget.offlineTaskCount > 0 &&
              health != null)
            AccountImportSelector(
              offlineTaskCount: widget.offlineTaskCount,
              value: _importChoice,
              enabled: !_busy,
              onChanged: (OfflineImportChoice next) =>
                  setState(() => _importChoice = next),
            ),
        ],
      ),
    );
  }
}
