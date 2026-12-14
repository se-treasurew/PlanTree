import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_sync_feedback.dart';

/// Reusable email + 6-digit verification code fields with a 60s send cooldown.
class EmailCodeFields extends StatefulWidget {
  const EmailCodeFields({
    super.key,
    required this.emailController,
    required this.codeController,
    required this.enabled,
    required this.onSendCode,
    required this.onError,
    this.emailLabel = '邮箱',
  });

  final TextEditingController emailController;
  final TextEditingController codeController;
  final bool enabled;
  final Future<void> Function(String email) onSendCode;
  final ValueChanged<String?> onError;
  final String emailLabel;

  @override
  State<EmailCodeFields> createState() => _EmailCodeFieldsState();
}

class _EmailCodeFieldsState extends State<EmailCodeFields> {
  bool _sending = false;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || _cooldown > 0 || !widget.enabled) return;
    final String email = widget.emailController.text.trim();
    if (!isValidAccountEmail(email)) {
      widget.onError('请输入有效的邮箱地址。');
      return;
    }
    setState(() => _sending = true);
    widget.onError(null);
    try {
      await widget.onSendCode(email);
      if (!mounted) return;
      _startCooldown();
    } catch (error) {
      if (mounted) widget.onError(accountSyncErrorText(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldown <= 1) {
        timer.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String sendLabel = _sending
        ? '发送中…'
        : (_cooldown > 0 ? '${_cooldown}s 后重发' : '发送验证码');
    final touch = Theme.of(context).platform == TargetPlatform.android;
    final code = TextFormField(
      key: const ValueKey<String>('account_sync_email_code'),
      controller: widget.codeController,
      enabled: widget.enabled,
      decoration: const InputDecoration(labelText: '邮箱验证码', hintText: '6 位数字'),
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      enableSuggestions: false,
      validator: (String? value) {
        final String trimmed = value?.trim() ?? '';
        return RegExp(r'^\d{6}$').hasMatch(trimmed) ? null : '请输入 6 位数字验证码。';
      },
    );
    final send = LinearSurfaceButton(
      key: const ValueKey<String>('account_sync_send_code'),
      label: sendLabel,
      touchTarget: touch,
      onTap: !widget.enabled || _sending || _cooldown > 0
          ? null
          : () => unawaited(_send()),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.space3,
      children: <Widget>[
        TextFormField(
          key: const ValueKey<String>('account_sync_email'),
          controller: widget.emailController,
          enabled: widget.enabled && !_sending,
          decoration: InputDecoration(
            labelText: widget.emailLabel,
            hintText: 'name@example.com',
          ),
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          validator: (String? value) =>
              isValidAccountEmail(value ?? '') ? null : '请输入有效的邮箱地址。',
        ),
        LayoutBuilder(
          builder: (context, bounds) {
            if (touch &&
                bounds.maxWidth <
                    MediaQuery.textScalerOf(context).scale(12) * 13 +
                        tokens.touchTargetMin) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  code,
                  SizedBox(height: tokens.space2),
                  send,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: code),
                SizedBox(width: tokens.space2),
                Padding(
                  padding: EdgeInsets.only(top: touch ? 0 : tokens.space1),
                  child: send,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
