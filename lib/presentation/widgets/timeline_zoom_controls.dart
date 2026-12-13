import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import 'linear_action_target.dart';

export 'timeline_zoom_pan_surface.dart';

/// Floating Crisp Light bottom-right zoom & reset pill shared by the Main Panel
/// and Desktop Note timelines (aligned with Target Tree's canvas control bar).
class TimelineZoomControlsBar extends StatelessWidget {
  const TimelineZoomControlsBar({
    super.key,
    required this.keyPrefix,
    required this.scalePercent,
    required this.onZoomOut,
    required this.onReset,
    required this.onZoomIn,
    this.compact = false,
  });

  final String keyPrefix;
  final int scalePercent;
  final VoidCallback onZoomOut, onReset, onZoomIn;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final double h = compact ? 22 : 26;
    return Container(
      padding: EdgeInsets.all(compact ? 2 : 3),
      decoration: BoxDecoration(
        color: tokens.bgSurface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ZoomPillButton(
            key: ValueKey<String>('${keyPrefix}_zoom_out'),
            height: h,
            icon: Icons.remove_rounded,
            tooltip: '缩小时间轴',
            compact: compact,
            onTap: onZoomOut,
          ),
          SizedBox(width: compact ? 1 : 2),
          _ZoomPillButton(
            key: ValueKey<String>('${keyPrefix}_zoom_reset'),
            height: h,
            label: '$scalePercent%',
            tooltip: '恢复默认大小与位置',
            compact: compact,
            highlighted: scalePercent != 100,
            onTap: onReset,
          ),
          SizedBox(width: compact ? 1 : 2),
          _ZoomPillButton(
            key: ValueKey<String>('${keyPrefix}_zoom_in'),
            height: h,
            icon: Icons.add_rounded,
            tooltip: '放大时间轴',
            compact: compact,
            onTap: onZoomIn,
          ),
        ],
      ),
    );
  }
}

class _ZoomPillButton extends StatefulWidget {
  const _ZoomPillButton({
    super.key,
    required this.height,
    required this.tooltip,
    required this.compact,
    required this.onTap,
    this.icon,
    this.label,
    this.highlighted = false,
  });

  final double height;
  final String tooltip;
  final bool compact;
  final VoidCallback onTap;
  final IconData? icon;
  final String? label;
  final bool highlighted;

  @override
  State<_ZoomPillButton> createState() => _ZoomPillButtonState();
}

class _ZoomPillButtonState extends State<_ZoomPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    final Color bg = _hovered
        ? tokens.bgHover
        : (widget.highlighted ? tokens.bgSelected : tokens.bgSurface);
    final Color fg = widget.highlighted
        ? tokens.accentPrimary
        : (_hovered ? tokens.textPrimary : tokens.textSecondary);

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: LinearActionTarget(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            height: widget.height,
            constraints: BoxConstraints(minWidth: widget.height),
            padding: EdgeInsets.symmetric(
              horizontal: widget.label != null ? (widget.compact ? 5 : 7) : 0,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            ),
            child: widget.label != null
                ? Text(
                    widget.label!,
                    style: AppTheme.tabular(
                      baseLabel.copyWith(
                        fontSize: widget.compact ? 10 : 11,
                        fontWeight: widget.highlighted
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  )
                : Icon(
                    widget.icon,
                    size: widget.compact ? 13 : 14.5,
                    color: fg,
                  ),
          ),
        ),
      ),
    );
  }
}
