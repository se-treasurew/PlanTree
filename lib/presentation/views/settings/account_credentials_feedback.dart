part of 'account_credentials_fields.dart';

class _StatusBox extends StatelessWidget {
  const _StatusBox({required this.text, required this.isWarning});

  final String text;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      padding: EdgeInsets.all(tokens.space3),
      decoration: BoxDecoration(
        color: isWarning ? tokens.semanticOverdueBg : tokens.bgCanvas,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: isWarning ? tokens.semanticOverdue : tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: isWarning ? tokens.semanticOverdue : tokens.textSecondary,
          height: 1.45,
        ),
      ),
    );
  }
}

class _TextActionLink extends StatefulWidget {
  const _TextActionLink({
    super.key,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_TextActionLink> createState() => _TextActionLinkState();
}

class _TextActionLinkState extends State<_TextActionLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color color = !widget.enabled
        ? tokens.textMuted
        : (_hovered ? tokens.accentPrimary : tokens.textSecondary);
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: Container(
          constraints: Theme.of(context).platform == TargetPlatform.android
              ? BoxConstraints(minHeight: tokens.touchTargetMin)
              : null,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space1,
            vertical: tokens.space1,
          ),
          child: Text(
            widget.label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: color, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    );
  }
}
