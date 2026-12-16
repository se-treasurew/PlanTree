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

part 'account_sign_in_state.dart';

class AccountSignInDialog extends StatefulWidget {
  const AccountSignInDialog({
    super.key,
    required this.controller,
    this.account,
    this.offlineTaskCount = 0,
    this.protectPlanning = false,
  });

  final AccountSyncController controller;
  final SyncAccount? account;
  final int offlineTaskCount;
  final bool protectPlanning;

  @override
  State<AccountSignInDialog> createState() => _AccountSignInDialogState();
}

class _AccountSignInDialogState extends _SignInState {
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
                setState(() => _rememberChoice = next),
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
          if (widget.protectPlanning)
            const Text('离线库包含规划记录，将完整保留在本机。登录后只同步账号数据，切回离线可继续使用原库。'),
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
