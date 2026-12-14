import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/services/period_calendar_service.dart';
import '../widgets/task_color_mark.dart';

class MobileCalendarYear extends StatelessWidget {
  const MobileCalendarYear({
    super.key,
    required this.months,
    required this.date,
    required this.today,
    required this.onSelect,
  });
  final List<CalendarMonth> months;
  final DateTime date, today;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns =
            bounds.maxWidth < 360 ||
                MediaQuery.textScalerOf(context).scale(12) > 16
            ? 3
            : 4;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.space2),
          child: Column(
            children: [
              for (int i = 0; i < months.length; i += columns)
                Row(
                  children: [
                    for (final month in months.skip(i).take(columns))
                      Expanded(
                        child: _MonthTile(
                          month: month,
                          selected: month.date.month == date.month,
                          current:
                              month.date.year == today.year &&
                              month.date.month == today.month,
                          onTap: () => onSelect(month.date),
                        ),
                      ),
                  ],
                ),
              Padding(
                padding: EdgeInsets.symmetric(vertical: tokens.space2),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: tokens.space4,
                  runSpacing: tokens.space1,
                  children: [
                    _Legend('有日任务', tokens.textSecondary),
                    _Legend('日任务逾期', tokens.semanticOverdue),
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

class _Legend extends StatelessWidget {
  const _Legend(this.name, this.color);
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: context.tokens.space2, color: color),
      SizedBox(width: context.tokens.space1),
      Text(
        name,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: context.tokens.textSecondary),
      ),
    ],
  );
}

class _MonthTile extends StatelessWidget {
  const _MonthTile({
    required this.month,
    required this.selected,
    required this.current,
    required this.onTap,
  });
  final CalendarMonth month;
  final bool selected, current;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    final key = PeriodKeyUtils.formatMonthKey(month.date);
    final count = month.days.where((day) => day.tasks.isNotEmpty).length;
    final late = month.days.where((day) => day.hasOverdue).length;
    final goals = month.tasks;
    final name = '${month.date.month}月';
    final summary = '$name，${goals.length} 个月任务，$count 天有任务，$late 天有逾期';
    return Semantics(
      label: summary,
      button: true,
      selected: selected,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: goals.isEmpty ? summary : '$summary\n${goals.first.title}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          key: ValueKey('mobile_period_$key'),
          onTap: onTap,
          child: Container(
            margin: EdgeInsets.all(tokens.space1 / 2),
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space1,
              vertical: tokens.space2,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              color: selected ? tokens.bgSelected : tokens.bgSurface,
              border: Border.all(
                color: selected ? tokens.accentPrimary : tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            name,
                            style: AppTheme.tabular(type.titleSmall!).copyWith(
                              color: current || selected
                                  ? tokens.accentPrimary
                                  : tokens.textPrimary,
                              decoration: current
                                  ? TextDecoration.underline
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (goals.isNotEmpty)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: TaskColorText(
                            '${goals.length}',
                            color: goals.first.color,
                            style: AppTheme.tabular(type.labelSmall!)
                                .copyWith(color: tokens.textSecondary),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: tokens.space1),
                SizedBox(
                  width: double.infinity,
                  height: tokens.touchTargetMin,
                  child: CustomPaint(painter: _ActivityPainter(month, tokens)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Map each day to its actual Monday-first slot in a seven-by-six matrix.
class _ActivityPainter extends CustomPainter {
  const _ActivityPainter(this.month, this.tokens);
  final CalendarMonth month;
  final AppTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width / 7, size.height / 6);
    final start = (size.width - unit * 7) / 2;
    final paint = Paint();
    final leading = month.date.weekday - 1;
    for (final day in month.days) {
      final slot = leading + day.date.day - 1;
      paint.color = day.hasOverdue
          ? tokens.semanticOverdue
          : day.tasks.isEmpty
          ? tokens.borderSubtle
          : tokens.textSecondary;
      canvas.drawCircle(
        Offset(start + (slot % 7 + 0.5) * unit, (slot ~/ 7 + 0.5) * unit),
        unit * 0.28,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ActivityPainter oldDelegate) =>
      month != oldDelegate.month || tokens != oldDelegate.tokens;
}
