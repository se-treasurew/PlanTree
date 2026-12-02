import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/sync_profile.dart';
import '../../../domain/models/sync_session.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_credentials_fields.dart';
import 'account_import_selector.dart';
import 'account_reset_password_dialog.dart';
import 'account_server_fields.dart';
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
  final TextEditingController _email = TextEditingController();
  final TextEditingController _emailCode = TextEditingController();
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
  String? _notice;
  bool _register = false;
  bool _checking = false;
  bool _submitting = false;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    _email.dispose();
    _emailCode.dispose();
    super.dispose();
  }

  Uri? get _address => parseAccountServerAddress(_server.text);
  bool get _busy => _checking || _submitting;

  Future<void> _check() async {
    final Uri? address = _address;
    if (_busy) return;
    if (address == null) {
      setState(() => _error = '请输入完整的服务器地址（如 https://plan.example.com）。');
      return;
    }
    if (needsInsecureHttpConsent(address) && !_allowInsecureHttp) {
      setState(() => _error = '请先勾选确认明文 HTTP 风险，再检测服务器。');
      return;
    }
    setState(() => (_checking = true, _error = null, _notice = null));
    try {
      final SyncServerHealth health = await widget.controller.checkServer(
        address,
        allowInsecureHttp: _allowInsecureHttp,
      );
      if (!mounted) return;
      setState(() {
        _health = health;
        if (!health.allowRegistration) _register = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _health = null;
          _error = accountSyncErrorText(error);
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openForgotPassword() async {
    final Uri? address = _address;
    if (address == null) return;
    final bool? ok = await showAccountResetPasswordDialog(
      context,
      controller: widget.controller,
      server: address,
      allowInsecureHttp: _allowInsecureHttp,
    );
    if (ok == true && mounted) {
      setState(() => (_error = null, _notice = '密码已重置，请使用新密码登录。'));
    }
  }

  Future<void> _submit() async {
    final Uri? address = _address;
    final SyncServerHealth? health = _health;
    if (address == null || _busy || health == null) return;
    if (_register && health.requireEmailVerification && !health.emailEnabled) {
      setState(() => _error = '服务器暂未配置邮件服务，请联系管理员。');
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) return;
    if (needsInsecureHttpConsent(address) && !_allowInsecureHttp) {
      setState(() => _error = '请先勾选确认明文 HTTP 风险。');
      return;
    }
    setState(() => (_submitting = true, _error = null, _notice = null));
    final bool withEmail = _register && health.requireEmailVerification;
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
        email: withEmail ? _email.text.trim() : null,
        emailCode: withEmail ? _emailCode.text.trim() : null,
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
    final Uri? address = _address;
    final SyncServerHealth? health = _health;
    final bool blockedRegister =
        _register &&
        health?.requireEmailVerification == true &&
        health?.emailEnabled != true;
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
            onTap: health == null || _busy || blockedRegister
                ? null
                : () => unawaited(_submit()),
          ),
        ],
        children: <Widget>[
          AccountServerFields(
            serverController: _server,
            busy: _busy,
            checking: _checking,
            readOnly: widget.account != null,
            needsHttpConsent:
                address != null && needsInsecureHttpConsent(address),
            allowInsecureHttp: _allowInsecureHttp,
            health: health,
            notice: _notice,
            error: _error,
            onServerChanged: () => setState(() {
              _health = null;
              _error = null;
              _register = _allowInsecureHttp = false;
            }),
            onAllowHttpChanged: (bool next) => setState(() {
              _allowInsecureHttp = next;
              _health = null;
              _error = null;
            }),
            onCheck: () => unawaited(_check()),
          ),
          AccountCredentialsFields(
            usernameController: _username,
            passwordController: _password,
            emailController: _email,
            emailCodeController: _emailCode,
            busy: _busy,
            readOnlyUsername: widget.account != null,
            showRegistration:
                health?.allowRegistration == true && widget.account == null,
            requiresEmail: health?.requireEmailVerification == true,
            emailEnabled: health?.emailEnabled == true,
            register: _register,
            onRegisterChanged: (bool next) => setState(() {
              _register = next;
              _error = null;
            }),
            onSendRegisterCode: (String email) => widget.controller
                .sendEmailCode(
                  server: address!,
                  email: email,
                  purpose: 'register',
                  allowInsecureHttp: _allowInsecureHttp,
                ),
            onError: (String? msg) => setState(() => _error = msg),
            onSubmit: () => unawaited(_submit()),
            onForgotPassword: health?.emailEnabled == true && address != null
                ? () => unawaited(_openForgotPassword())
                : null,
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
