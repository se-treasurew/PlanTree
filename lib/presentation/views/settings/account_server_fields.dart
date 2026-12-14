import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/sync_session.dart';
import 'account_import_selector.dart';

/// Server URL input with an inline same-height probe button, optional HTTP risk
/// consent, and compact connection status feedback.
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
      spacing: tokens.space2,
      children: <Widget>[
        Text(
          '服务器',
          style: textTheme.labelMedium?.copyWith(
            color: tokens.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  key: const ValueKey<String>('account_sync_server'),
                  controller: serverController,
                  enabled: !busy,
                  readOnly: readOnly,
                  decoration: const InputDecoration(
                    hintText: 'https://plan.example.com',
                  ),
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (_) => onServerChanged(),
                  onFieldSubmitted: (_) => onCheck(),
                ),
              ),
              SizedBox(width: tokens.space2),
              _InlineCheckButton(
                checking: checking,
                enabled: !busy,
                onTap: onCheck,
              ),
            ],
          ),
        ),
        if (health != null)
          Row(
            children: <Widget>[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: tokens.semanticDone,
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: tokens.space2),
              Expanded(
                child: Text(
                  health!.allowRegistration ? '连接正常 · 已开放注册' : '连接正常 · 注册关闭',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.semanticDone,
                  ),
                ),
              ),
            ],
          ),
        if (needsHttpConsent)
          InsecureHttpConsentBox(
            accepted: allowInsecureHttp,
            enabled: !busy && !readOnly,
            onChanged: onAllowHttpChanged,
          ),
        if (notice != null)
          _FeedbackBanner(
            text: notice!,
            color: tokens.semanticDone,
            background: tokens.bgCanvas,
            border: tokens.borderSubtle,
          ),
        if (error != null)
          _FeedbackBanner(
            text: error!,
            color: tokens.semanticOverdue,
            background: tokens.semanticOverdueBg,
            border: tokens.semanticOverdue,
          ),
      ],
    );
  }
}

class _InlineCheckButton extends StatefulWidget {
  const _InlineCheckButton({
    required this.checking,
    required this.enabled,
    required this.onTap,
  });

  final bool checking;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_InlineCheckButton> createState() => _InlineCheckButtonState();
}

class _InlineCheckButtonState extends State<_InlineCheckButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color bg = (_hovered && widget.enabled)
        ? tokens.bgHover
        : tokens.bgCanvas;
    final Color fg = widget.enabled ? tokens.textPrimary : tokens.textMuted;
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: const ValueKey<String>('account_sync_check_server'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          constraints: Theme.of(context).platform == TargetPlatform.android
              ? BoxConstraints(
                  minWidth: tokens.touchTargetMin,
                  minHeight: tokens.touchTargetMin,
                )
              : null,
          duration: tokens.hoverDuration,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: tokens.space3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: _hovered && widget.enabled
                  ? tokens.borderStrong
                  : tokens.borderSubtle,
              width: tokens.borderWidth,
            ),
          ),
          child: Text(
            widget.checking ? '检测中…' : '检测',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: fg, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.text,
    required this.color,
    required this.background,
    required this.border,
  });

  final String text;
  final Color color;
  final Color background;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space3,
        vertical: tokens.space2,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: border, width: tokens.borderWidth),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}
