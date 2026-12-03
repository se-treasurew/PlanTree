import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';

/// Single day cell inside [MiniCalendarGrid].
class MiniCalendarCell extends StatefulWidget {
  const MiniCalendarCell({
    super.key,
    required this.date,
    required this.inMonth,
    required this.isSelected,
    required this.isToday,
    required this.isDisabled,
    required this.onTap,
  });

  final DateTime date;
  final bool inMonth;
  final bool isSelected;
  final bool isToday;
  final bool isDisabled;
  final VoidCallback? onTap;

  @override
  State<MiniCalendarCell> createState() => _MiniCalendarCellState();
}

class _MiniCalendarCellState extends State<MiniCalendarCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool touchTarget =
        Theme.of(context).platform == TargetPlatform.android;
    final bool enabled = widget.onTap != null;

    final Color bg = widget.isSelected
        ? tokens.bgSelected
        : (_hovered && enabled ? tokens.bgHover : tokens.bgSurface);

    final Color fg = widget.isDisabled
        ? tokens.borderStrong
        : (widget.isSelected
              ? tokens.accentPrimary
              : (widget.inMonth ? tokens.textPrimary : tokens.textMuted));

    final Border? border = (widget.isSelected || widget.isToday)
        ? Border.all(color: tokens.accentPrimary, width: tokens.borderWidth)
        : null;

    return Padding(
      padding: EdgeInsets.all(touchTarget ? 0 : 2),
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          key: ValueKey<String>(
            'mini_cal_day_${PeriodKeyUtils.formatDayKey(widget.date)}',
          ),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            height: touchTarget ? tokens.touchTargetMin : 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: border,
            ),
            child: Text(
              '${widget.date.day}',
              style: AppTheme.tabular(
                Theme.of(context).textTheme.bodySmall!.copyWith(
                  color: fg,
                  fontWeight: (widget.isSelected || widget.isToday)
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
