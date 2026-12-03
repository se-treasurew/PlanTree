import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/sync_profile.dart';
import '../../../domain/models/sync_session.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import 'account_credentials_fields.dart';
import 'account_import_selector.dart';
import 'account_mode_segmented_bar.dart';
import 'account_reset_password_dialog.dart';
import 'account_server_fields.dart';
import 'account_sync_button.dart';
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
  late bool _rememberPassword = widget.controller.savedRememberPassword;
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
  bool _autofilledPassword = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSavedPassword());
  }

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _server,
      _username,
      _password,
      _email,
      _emailCode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Uri? get _address => parseAccountServerAddress(_server.text);
  bool get _busy => _checking || _submitting;

  Future<void> _loadSavedPassword() async {
    final Uri? address = _address;
    final String identifier = _username.text.trim();
    if (address == null || identifier.isEmpty) return;
    final String? saved = await widget.controller.loadSavedPassword(
      server: address,
      identifier: identifier,
      allowInsecureHttp: _allowInsecureHttp,
    );
    if (!mounted || saved == null || saved.isEmpty) return;
    if (_password.text.isEmpty &&
        _address == address &&
        _username.text.trim() == identifier) {
      setState(() {
        _password.text = saved;
        _rememberPassword = true;
        _autofilledPassword = true;
      });
    }
  }

  void _clearAutofilledPassword() {
    if (!_autofilledPassword) return;
    _password.clear();
    _autofilledPassword = false;
  }

  Uri? _requireReadyAddress({required bool silent, String? httpSuffix}) {
    final Uri? address = _address;
    if (address == null) {
      if (!silent) {
        setState(() => _error = '请输入完整的服务器地址（如 https://plan.example.com）。');
      }
      return null;
    }
    if (needsInsecureHttpConsent(address) && !_allowInsecureHttp) {
      if (!silent) {
        setState(() => _error = '请先勾选确认明文 HTTP 风险${httpSuffix ?? '。'}');
      }
      return null;
    }
    return address;
  }

  Future<SyncServerHealth?> _check({bool silentValidation = false}) async {
    if (_busy) return _health;
    final Uri? address = _requireReadyAddress(
      silent: silentValidation,
      httpSuffix: '，再检测服务器。',
    );
    if (address == null) return null;
    setState(() => (_checking = true, _error = null, _notice = null));
    try {
      final SyncServerHealth health = await widget.controller.checkServer(
        address,
        allowInsecureHttp: _allowInsecureHttp,
      );
      if (!mounted) return null;
      setState(() => _health = health);
      return health;
    } catch (error) {
      if (mounted) {
        setState(() => (_health = null, _error = accountSyncErrorText(error)));
      }
      return null;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _onModeChanged(bool register) {
    if (_busy || _register == register) return;
    if (register) _clearAutofilledPassword();
    setState(() => (_register = register, _error = null, _notice = null));
    if (register && _health == null) unawaited(_check(silentValidation: true));
    if (!register && _password.text.isEmpty) unawaited(_loadSavedPassword());
  }

  Future<void> _openForgotPassword() async {
    if (_busy) return;
    final SyncServerHealth? health = _health ?? await _check();
    final Uri? address = _address;
    if (!mounted || health == null || address == null) return;
    if (!health.emailEnabled) {
      setState(() => _error = '当前服务器未配置邮件服务，请联系管理员在后台重置密码。');
      return;
    }
    final bool? ok = await showAccountResetPasswordDialog(
      context,
      controller: widget.controller,
      server: address,
      allowInsecureHttp: _allowInsecureHttp,
    );
    if (ok == true && mounted) {
      _clearAutofilledPassword();
      setState(() => (_error = null, _notice = '密码已重置，请使用新密码登录。'));
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final Uri? address = _requireReadyAddress(silent: false);
    if (address == null) return;
    final SyncServerHealth? health = _health;
    if (_register && (health == null || !health.allowRegistration)) return;
    if (_register && health!.requireEmailVerification && !health.emailEnabled) {
      setState(() => _error = '服务器暂未配置邮件服务，请联系管理员。');
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => (_submitting = true, _error = null, _notice = null));
    final bool withEmail =
        _register && health?.requireEmailVerification == true;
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
        rememberPassword: _rememberPassword,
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
    final bool isRelogin = widget.account != null;
    final bool blockedRegister =
        _register &&
        (health == null ||
            !health.allowRegistration ||
            (health.requireEmailVerification && !health.emailEnabled));
    final String submitLabel = _submitting
        ? '连接中…'
        : (isRelogin ? '重新登录' : (_register ? '注册并同步' : '连接并同步'));
    final bool showImport =
        !isRelogin &&
        widget.offlineTaskCount > 0 &&
        (!_register || health?.allowRegistration == true);

    return Form(
      key: _form,
      child: AccountSyncDialogFrame(
        title: isRelogin ? '重新登录同步账号' : '连接同步服务器',
        onClose: _submitting ? null : () => Navigator.of(context).pop(),
        actions: <Widget>[
          AccountSyncButton(
            label: '取消',
            onTap: _submitting ? null : () => Navigator.of(context).pop(),
          ),
          AccountSyncButton(
            key: const ValueKey<String>('account_sync_continue'),
            label: submitLabel,
            isPrimary: true,
            onTap: _busy || blockedRegister ? null : () => unawaited(_submit()),
          ),
        ],
        children: <Widget>[
          if (!isRelogin)
            AccountModeSegmentedBar(
              register: _register,
              enabled: !_busy,
              onChanged: _onModeChanged,
            ),
          AccountServerFields(
            serverController: _server,
            busy: _busy,
            checking: _checking,
            readOnly: isRelogin,
            needsHttpConsent:
                address != null && needsInsecureHttpConsent(address),
            allowInsecureHttp: _allowInsecureHttp,
            health: health,
            notice: _notice,
            error: _error,
            onServerChanged: () {
              _clearAutofilledPassword();
              setState(
                () =>
                    (_health = null, _error = null, _allowInsecureHttp = false),
              );
            },
            onAllowHttpChanged: (bool next) => setState(
              () => (_allowInsecureHttp = next, _health = null, _error = null),
            ),
            onCheck: () => unawaited(_check()),
          ),
          AccountCredentialsFields(
            usernameController: _username,
            passwordController: _password,
            emailController: _email,
            emailCodeController: _emailCode,
            busy: _busy,
            checking: _checking,
            readOnlyUsername: isRelogin,
            register: _register,
            health: health,
            rememberPassword: _rememberPassword,
            onRememberPasswordChanged: (bool next) =>
                setState(() => _rememberPassword = next),
            onUsernameChanged: _clearAutofilledPassword,
            onSendRegisterCode: (String email) =>
                widget.controller.sendEmailCode(
                  server: address!,
                  email: email,
                  purpose: 'register',
                  allowInsecureHttp: _allowInsecureHttp,
                ),
            onError: (String? msg) => setState(() => _error = msg),
            onSubmit: () => unawaited(_submit()),
            onForgotPassword: () => unawaited(_openForgotPassword()),
          ),
          if (showImport)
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
