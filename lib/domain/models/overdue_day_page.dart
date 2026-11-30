import 'task_item.dart';

/// Overdue uncompleted DAY tasks grouped under a single calendar day (`YYYY-MM-DD`).
class OverdueDayGroup {
  const OverdueDayGroup({
    required this.periodKey,
    required this.daysOverdue,
    required this.tasks,
  });

  final String periodKey;
  final int daysOverdue;
  final List<TaskItem> tasks;
}

/// Progressive overdue window result for Day View's collapsible overdue bar.
///
/// Initial expansion (`expansionSteps == 0`) covers `[today - 3d, today - 1d]`.
/// Each click of "查看更多" expands by one effective 7-day window containing
/// earlier overdue tasks until all history is loaded.
class OverdueDayPage {
  const OverdueDayPage({
    required this.groups,
    required this.visibleTaskCount,
    required this.recentThreeDayCount,
    required this.totalOverdueCount,
    required this.hasMoreEarlier,
    required this.earlierRemainingCount,
    required this.expansionSteps,
  });

  final List<OverdueDayGroup> groups;
  final int visibleTaskCount;
  final int recentThreeDayCount;
  final int totalOverdueCount;
  final bool hasMoreEarlier;
  final int earlierRemainingCount;
  final int expansionSteps;

  /// True when tasks older than 3 days exist (used to show `+` badge indicator
  /// on the collapsed overdue bar).
  bool get hasOlderThanThreeDays => totalOverdueCount > recentThreeDayCount;
}
