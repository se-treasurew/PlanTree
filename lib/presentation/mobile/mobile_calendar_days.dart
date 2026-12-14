import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/period_calendar_service.dart';
import '../widgets/period_formatters.dart';

part 'mobile_calendar_marks.dart';

/// A single Monday-first row for weeks, or the four to six rows of a month.
class MobileCalendarDays extends StatelessWidget {
  const MobileCalendarDays({
    super.key,
    required this.week,
    required this.days,
    required this.date,
    required this.today,
    required this.onSelect,
  });

  final bool week;
  final List<CalendarDay> days;
  final DateTime date, today;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    final leading = days.first.date.weekday - DateTime.monday;
    final em = MediaQuery.textScalerOf(context).scale(12);
    final height = (week ? em * 3.2 + tokens.space6 : em * 2.8 + tokens.space6)
        .clamp(tokens.touchTargetMin + tokens.space3, double.infinity);
    return LayoutBuilder(
      builder: (context, bounds) {
        // Keep all seven dates visible, including on phones below 336 dp.
        final inset = ((bounds.maxWidth - 7 * tokens.touchTargetMin) / 2).clamp(
          0.0,
          tokens.space3,
        );
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: Column(
            children: [
              if (!week)
                Padding(
                  padding: EdgeInsets.only(bottom: tokens.space2),
                  child: Row(
                    children: [
                      for (final weekday in PeriodFormatters.weekdayShortLabels)
                        Expanded(
                          child: Center(
                            child: Text(
                              weekday,
                              style: type.labelSmall?.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              for (
                var rowStart = -leading;
                rowStart < days.length;
                rowStart += 7
              )
                SizedBox(
                  height: height,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = rowStart; i < rowStart + 7; i++)
                        Expanded(
                          child: i < 0 || i >= days.length
                              ? const SizedBox.shrink()
                              : _CalendarDayCell(
                                  day: days[i],
                                  week: week,
                                  selected: days[i].date == date,
                                  today: days[i].date == today,
                                  onTap: () => onSelect(days[i].date),
                                ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CalendarDayCell extends StatelessWidget {
  const _CalendarDayCell({
    required this.day,
    required this.week,
    required this.selected,
    required this.today,
    required this.onTap,
  });
  final CalendarDay day;
  final bool week, selected, today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    final date = day.date;
    final label = PeriodFormatters.formatDayHeader(date);
    final accent = tokens.accentPrimary;
    final markToday = today && !week;
    final dayStyle = AppTheme.tabular(
      week ? type.titleMedium! : type.bodyMedium!,
    );
    return Semantics(
      label:
          '$label${today ? "，今天" : ""}，${day.tasks.length} 项任务${day.hasOverdue ? "，含逾期" : ""}',
      button: true,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        key: ValueKey('mobile_period_${PeriodKeyUtils.formatDayKey(date)}'),
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        // Each month cell contributes half of the gutter. The hit region
        // still includes that space, even on a screen narrower than 336dp.
        child: Container(
          color: week ? null : tokens.bgSunken,
          padding: EdgeInsets.all(tokens.borderWidth / (week ? 1 : 2)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: week
                  ? BorderRadius.circular(tokens.radiusMd)
                  : null,
              color: selected ? tokens.bgSelected : tokens.bgSurface,
              border: selected || week
                  ? Border.all(
                      color: selected ? accent : tokens.borderSubtle,
                      width: tokens.borderWidth,
                    )
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (week)
                  Text(
                    PeriodFormatters.weekdayShortLabels[date.weekday - 1],
                    style: type.labelSmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.space1,
                        vertical: week ? 0 : tokens.borderWidth * 2,
                      ),
                      foregroundDecoration: markToday
                          ? BoxDecoration(
                              border: Border.all(
                                color: accent,
                                width: tokens.borderWidth * 2,
                              ),
                              borderRadius: BorderRadius.circular(
                                tokens.radiusSm,
                              ),
                            )
                          : null,
                      child: Text(
                        '${date.day}',
                        style: dayStyle.copyWith(
                          height: 1.3,
                          fontWeight: today || selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: today || selected
                              ? accent
                              : tokens.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: tokens.space1,
                  child: today && week
                      ? Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            width: tokens.space4,
                            height: tokens.borderWidth * 2,
                            child: ColoredBox(color: accent),
                          ),
                        )
                      : null,
                ),
                _DayMarks(day: day, week: week),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
