import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/sync_session.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_import_selector.dart';

/// Server URL input, optional non-loopback HTTP risk checkbox, and health-check
/// status row for [AccountSignInDialog].
class AccountServerFields extends StatelessWidget {
  const AccountServerFields({
    super.key,
    required this.serverController,
    required this.busy,
    required this.checking,
    required this.readOnly,
    required this.needsHttpConsent,
    required this.allowInsecureHttp,
    required this.health,
    required this.onServerChanged,
    required this.onAllowHttpChanged,
    required this.onCheck,
    this.notice,
    this.error,
  });

  final TextEditingController serverController;
  final bool busy;
  final bool checking;
  final bool readOnly;
  final bool needsHttpConsent;
  final bool allowInsecureHttp;
  final SyncServerHealth? health;
  final VoidCallback onServerChanged;
  final ValueChanged<bool> onAllowHttpChanged;
  final VoidCallback onCheck;
  final String? notice;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: tokens.space3,
      children: <Widget>[
        TextFormField(
          key: const ValueKey<String>('account_sync_server'),
          controller: serverController,
          enabled: !busy,
          readOnly: readOnly,
          decoration: const InputDecoration(
            labelText: '服务器地址',
            hintText: 'https://plan.example.com 或 http://127.0.0.1:8080',
          ),
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => onServerChanged(),
          onFieldSubmitted: (_) => onCheck(),
        ),
        if (needsHttpConsent)
          InsecureHttpConsentBox(
            accepted: allowInsecureHttp,
            enabled: !busy && !readOnly,
            onChanged: onAllowHttpChanged,
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: tokens.space3,
          runSpacing: tokens.space1,
          children: <Widget>[
            LinearSurfaceButton(
              key: const ValueKey<String>('account_sync_check_server'),
              label: checking ? '检测中…' : '检测服务器',
              onTap: busy ? null : onCheck,
            ),
            if (health != null)
              Text(
                health!.allowRegistration ? '连接正常 · 已开放注册' : '连接正常 · 注册关闭',
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.semanticDone,
                ),
              ),
          ],
        ),
        if (notice != null)
          Text(
            notice!,
            style: textTheme.bodySmall?.copyWith(color: tokens.semanticDone),
          ),
        if (error != null)
          Text(
            error!,
            style: textTheme.bodySmall?.copyWith(color: tokens.semanticOverdue),
          ),
      ],
    );
  }
}
