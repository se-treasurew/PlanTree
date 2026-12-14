part of 'account_sign_in_dialog.dart';

/// Own credentials and asynchronous operations for exactly one dialog route.
abstract class _SignInState extends State<AccountSignInDialog> {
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
  // An explicit opt-out takes precedence over saved credentials, even if the
  // secure store replies after the toggle or a round trip to registration.
  bool? _rememberChoice;
  bool get _rememberPassword =>
      _rememberChoice ?? widget.controller.savedRememberPassword;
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
    if (_rememberChoice == false) return;
    final Uri? address = _address;
    final String identifier = _username.text.trim();
    final allowHttp = _allowInsecureHttp;
    if (address == null || identifier.isEmpty) return;
    final String? saved = await widget.controller.loadSavedPassword(
      server: address,
      identifier: identifier,
      allowInsecureHttp: allowHttp,
    );
    if (!mounted ||
        _rememberChoice == false ||
        _allowInsecureHttp != allowHttp ||
        _register ||
        _submitting ||
        saved == null ||
        saved.isEmpty) {
      return;
    }
    if (_password.text.isEmpty &&
        _address == address &&
        _username.text.trim() == identifier) {
      setState(() {
        _password.text = saved;
        _rememberChoice = true;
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
}
