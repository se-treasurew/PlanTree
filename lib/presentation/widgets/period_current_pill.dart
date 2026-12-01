import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Fixed-width two-state current-period control used inside [PeriodNavBar]:
/// - When already viewing the current day/week/month/year: calm soft-indigo
///   non-interactive status badge (`今天` / `本周` / `本月` / `今年`).
/// - When viewing any other period: clear bordered return button with undo
///   arrow (`↩ 今天` / `↩ 本周` / `↩ 本月` / `↩ 今年`).
class PeriodCurrentPill extends StatefulWidget {
  const PeriodCurrentPill({
    super.key,
    required this.label,
    required this.isViewingCurrentPeriod,
    required this.onTap,
  });

  final String label;
  final bool isViewingCurrentPeriod;
  final VoidCallback onTap;

  @override
  State<PeriodCurrentPill> createState() => _PeriodCurrentPillState();
}

class _PeriodCurrentPillState extends State<PeriodCurrentPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelMedium ?? const TextStyle();

    if (widget.isViewingCurrentPeriod) {
      return Tooltip(
        message: '当前正在查看${widget.label}',
        waitDuration: const Duration(milliseconds: 350),
        child: SizedBox(
          width: 74,
          height: 28,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.bgSelected,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Text(
              widget.label,
              maxLines: 1,
              style: baseLabel.copyWith(
                fontWeight: FontWeight.w600,
                color: tokens.accentPrimary,
              ),
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: '回到${widget.label} (Ctrl+T)',
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            width: 74,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered ? tokens.bgHover : tokens.bgSurface,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                color: _hovered ? tokens.textSecondary : tokens.borderStrong,
                width: tokens.borderWidth,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.undo_rounded,
                  size: 13,
                  color: _hovered ? tokens.accentPrimary : tokens.textSecondary,
                ),
                const SizedBox(width: 3),
                Text(
                  widget.label,
                  maxLines: 1,
                  style: baseLabel.copyWith(
                    fontWeight: FontWeight.w500,
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
