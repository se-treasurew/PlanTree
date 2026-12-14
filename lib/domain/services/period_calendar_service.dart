import '../../core/utils/period_key_utils.dart';
import '../models/granularity.dart';
import '../models/task_item.dart';

/// A single local day. Calendar indicators never count cancelled work as overdue.
class CalendarDay {
  const CalendarDay._(this.date, this.tasks, this.hasOverdue);

  final DateTime date;
  final List<TaskItem> tasks;
  final bool hasOverdue;
}

class CalendarMonth {
  const CalendarMonth._(this.date, this.tasks, this.days);

  final DateTime date;
  final List<TaskItem> tasks;
  final List<CalendarDay> days;
}

class PeriodCalendar {
  const PeriodCalendar._(this.goals, this.days, this.months);

  final List<TaskItem> goals;

  /// Only the days in the selected week or month, with no adjacent padding.
  final List<CalendarDay> days;

  /// Only for the year overview, with daily activity and monthly goals.
  final List<CalendarMonth> months;
}

/// Groups one snapshot in a single pass. The text keys are normalized local
/// dates, so ISO weeks spanning two calendar years use the same lookup path.
abstract final class PeriodCalendarService {
  static PeriodCalendar build({
    required Granularity granularity,
    required DateTime date,
    required DateTime today,
    required Iterable<TaskItem> tasks,
  }) {
    final key = granularity.periodKeyForDate(date);
    final range = granularity.tryParsePeriodRange(key)!;
    final first = PeriodKeyUtils.formatDayKey(range.start);
    final last = PeriodKeyUtils.formatDayKey(range.end);
    final currentDay = PeriodKeyUtils.dateOnly(today);
    final byDate = <String, List<TaskItem>>{};
    final goals = <TaskItem>[];
    for (final task in tasks) {
      if (task.isDeleted) continue;
      final period = task.periodKey;
      if (task.granularity == granularity && period == key) {
        goals.add(task);
      }
      final inRange =
          task.granularity == Granularity.day &&
          period.compareTo(first) >= 0 &&
          period.compareTo(last) <= 0;
      final inYear =
          granularity == Granularity.year &&
          task.granularity == Granularity.month &&
          period.startsWith('$key-');
      if (inRange || inYear) {
        (byDate[period] ??= []).add(task);
      }
    }

    List<TaskItem> group(String key) => _sorted(byDate[key] ?? []);
    List<CalendarDay> days(DateTime start, int count) =>
        List<CalendarDay>.unmodifiable(
          List.generate(count, (index) {
            // Construct by calendar components instead of adding 24-hour days.
            final day = DateTime(start.year, start.month, start.day + index);
            final items = group(PeriodKeyUtils.formatDayKey(day));
            return CalendarDay._(
              day,
              items,
              day.isBefore(currentDay) && items.any((task) => task.isTodo),
            );
          }),
        );

    final isYear = granularity == Granularity.year;
    final count = switch (granularity) {
      Granularity.day => 1,
      Granularity.week => 7,
      Granularity.month => range.end.day,
      Granularity.year => 0,
    };
    return PeriodCalendar._(
      _sorted(goals),
      days(range.start, count),
      List<CalendarMonth>.unmodifiable([
        if (isYear)
          for (var month = 1; month <= 12; month++)
            CalendarMonth._(
              DateTime(date.year, month),
              group(PeriodKeyUtils.formatMonthKey(DateTime(date.year, month))),
              days(
                DateTime(date.year, month),
                DateTime(date.year, month + 1, 0).day,
              ),
            ),
      ]),
    );
  }

  static List<TaskItem> tasksFor(
    Iterable<TaskItem> tasks,
    Granularity granularity,
    String key,
  ) => _sorted([
    for (final task in tasks)
      if (!task.isDeleted &&
          task.granularity == granularity &&
          task.periodKey == key)
        task,
  ]);

  static List<TaskItem> _sorted(List<TaskItem> items) {
    if (items.isEmpty) return const [];
    items.sort(compareTasks);
    return List.unmodifiable(items);
  }

  /// Pending work first. Within a status, show the agenda chronologically
  /// and respect manual order for ties and unscheduled goals.
  static int compareTasks(TaskItem a, TaskItem b) {
    final status = a.status.dbValue.compareTo(b.status.dbValue);
    if (status != 0) return status;
    final time = (a.startMinute ?? 1440).compareTo(b.startMinute ?? 1440);
    if (time != 0) return time;
    final order = a.sortOrder.compareTo(b.sortOrder);
    if (order != 0) return order;
    final created = a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
    return created != 0 ? created : a.id.compareTo(b.id);
  }
}
