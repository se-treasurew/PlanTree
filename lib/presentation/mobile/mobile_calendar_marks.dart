part of 'mobile_calendar_days.dart';

class _DayMarks extends StatelessWidget {
  const _DayMarks({required this.day, required this.week});
  final CalendarDay day;
  final bool week;
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final unit = tokens.space1;
    final tasks = day.tasks;
    Color mark(TaskItem task) {
      final tag = task.color;
      if (!task.isTodo) return tokens.textMuted;
      if (tag != null) return tokens.taskColor(tag);
      return day.hasOverdue ? tokens.semanticOverdue : tokens.textSecondary;
    }

    if (week) {
      return SizedBox(
        height: tokens.space2,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final task in tasks.take(3))
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.borderWidth * 2,
                  ),
                  child: Container(
                    width: unit,
                    height: unit,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: mark(task),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final label = AppTheme.tabular(Theme.of(context).textTheme.labelSmall!);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: unit),
      child: Column(
        children: [
          for (var i = 0; i < 2; i++)
            Container(
              height: unit,
              margin: EdgeInsets.only(bottom: tokens.borderWidth * 2),
              decoration: i < tasks.length
                  ? BoxDecoration(
                      color: mark(tasks[i]),
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    )
                  : null,
            ),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(12),
            child: tasks.length > 2
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '+${tasks.length - 2}',
                      style: label.copyWith(color: tokens.textSecondary),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
