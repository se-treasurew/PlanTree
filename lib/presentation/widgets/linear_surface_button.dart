import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import 'linear_action_target.dart';

/// Restrained Linear-style flat button with 110ms hover transition, 1px hairline
/// border, and zero Material splash or elevation.
class LinearSurfaceButton extends StatefulWidget {
  const LinearSurfaceButton({
    super.key,
    required this.onTap,
    this.label,
    this.icon,
    this.tooltip,
    this.isPrimary = false,
    this.isDanger = false,
    this.isActive = false,
    this.compact = false,
    this.touchTarget = false,
  });

  final VoidCallback? onTap;
  final String? label;
  final IconData? icon;
  final String? tooltip;
  final bool isPrimary;
  final bool isDanger;
  final bool isActive;
  final bool compact;
  final bool touchTarget;

  @override
  State<LinearSurfaceButton> createState() => _LinearSurfaceButtonState();
}

class _LinearSurfaceButtonState extends State<LinearSurfaceButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool enabled = widget.onTap != null;

    final Color bg;
    final Color fg;
    final Color border;

    if (widget.isPrimary) {
      bg = enabled
          ? (_hovered
                ? tokens.accentPrimary.withValues(alpha: 0.9)
                : tokens.accentPrimary)
          : tokens.borderSubtle;
      fg = enabled ? tokens.bgSurface : tokens.textMuted;
      border = bg;
    } else if (widget.isDanger) {
      bg = (_hovered && enabled) ? tokens.semanticOverdueBg : tokens.bgSurface;
      fg = enabled ? tokens.semanticOverdue : tokens.textMuted;
      border = tokens.borderSubtle;
    } else if (widget.isActive) {
      bg = tokens.bgSelected;
      fg = tokens.accentPrimary;
      border = tokens.borderSubtle;
    } else {
      bg = (_hovered && enabled) ? tokens.bgHover : tokens.bgSurface;
      fg = enabled ? tokens.textPrimary : tokens.textMuted;
      border = tokens.borderSubtle;
    }

    final EdgeInsets padding = widget.compact
        ? EdgeInsets.symmetric(
            horizontal: widget.label == null ? 6 : tokens.space2,
            vertical: 5,
          )
        : EdgeInsets.symmetric(horizontal: tokens.space3, vertical: 6);

    Widget content = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: LinearActionTarget(
        primary: widget.isPrimary,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          constraints: widget.touchTarget
              ? BoxConstraints(
                  minWidth: tokens.touchTargetMin,
                  minHeight: tokens.touchTargetMin,
                )
              : null,
          padding: padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(color: border, width: tokens.borderWidth),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: widget.touchTarget
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: <Widget>[
              if (widget.icon != null)
                Icon(
                  widget.icon,
                  size: widget.touchTarget
                      ? (widget.label == null ? 18 : 16)
                      : 15,
                  color: fg,
                ),
              if (widget.icon != null && widget.label != null)
                const SizedBox(width: 6),
              if (widget.label != null)
                Flexible(
                  child: Text(
                    widget.label!,
                    textAlign: widget.touchTarget ? TextAlign.center : null,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: fg, fontWeight: FontWeight.w500),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      content = Tooltip(message: widget.tooltip!, child: content);
    }
    if (widget.touchTarget) {
      content = Semantics(button: true, enabled: enabled, child: content);
    }
    return content;
  }
}
