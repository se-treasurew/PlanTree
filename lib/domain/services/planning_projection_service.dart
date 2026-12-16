import '../../core/utils/period_key_utils.dart';
import '../models/granularity.dart';
import '../models/planning_snapshot.dart';
import '../models/task_item.dart';

/// Each view answers exactly one question. Swapping projections never changes
/// the task's parent, period, identity or status.
class PlanningProjectionService {
  const PlanningProjectionService();

  TreeProjection goals(PlanningSnapshot data) {
    final byParent = <String, List<TaskItem>>{};
    final byGoal = <String?, List<TaskItem>>{};
    final archived = <TaskItem>[];
    for (final task in data.tasks.values) {
      final parent = data.tasks[task.parentId];
      // Lift only the top archived node. Keep persisted paths unchanged.
      if (task.isArchived &&
          (parent == null
              ? data.goals[task.goalId]?.isArchived != true
              : data.archiveSource(parent) == null)) {
        archived.add(task);
      } else if (parent != null &&
          parent.granularity.canBeParentOf(task.granularity)) {
        (byParent[parent.id] ??= []).add(task);
      } else {
        final goal = data.goals[task.goalId];
        (byGoal[goal?.id] ??= []).add(task);
      }
    }

    Iterable<TreeDisplayNode> build(List<TaskItem>? items) {
      if (items == null) return const [];
      items.sort(_order);
      return items.map(
        (t) => TreeDisplayNode.current(t, build(byParent[t.id]), data),
      );
    }

    TreeDisplayNode goalNode(LongTermGoal goal) => TreeDisplayNode(
      nodeId: 'goal:${goal.id}',
      kind: DisplayKind.goal,
      goal: goal,
      title: goal.title,
      pendingBelow: data.pendingBelow('goal:${goal.id}'),
      children: build(byGoal[goal.id]),
    );
    final stored = [
      for (final goal in data.goals.values)
        if (goal.isArchived) goalNode(goal),
      ...build(archived),
    ];
    return TreeProjection([
      for (final goal in data.goals.values)
        if (!goal.isArchived) goalNode(goal),
      if (byGoal.containsKey(null))
        TreeDisplayNode(
          nodeId: 'independent',
          kind: DisplayKind.independent,
          title: '独立任务',
          children: build(byGoal[null]),
        ),
      if (stored.isNotEmpty)
        TreeDisplayNode(
          nodeId: 'archive',
          kind: DisplayKind.archive,
          title: '已归档',
          children: stored,
        ),
    ]);
  }

  static int _order(TaskItem a, TaskItem b) {
    final period = a.periodKey.compareTo(b.periodKey);
    if (period != 0) return period;
    final weight = a.sortOrder.compareTo(b.sortOrder);
    return weight != 0 ? weight : a.id.compareTo(b.id);
  }

  /// The repository and the tree must agree on ISO weeks that straddle
  /// a month or year boundary.
  Map<String, List<String>> weeksForMonth(DateTime selected) {
    final month = DateTime(selected.year, selected.month);
    final end = DateTime(selected.year, selected.month + 1, 0);
    final weeks = <String, List<String>>{};
    for (int i = 1; i <= end.day; i++) {
      final date = DateTime(month.year, month.month, i);
      (weeks[PeriodKeyUtils.formatIsoWeekKey(date)] ??= []).add(
        PeriodKeyUtils.formatDayKey(date),
      );
    }
    return weeks;
  }

  /// Match the calendar's primary scale and the rows it actually displays.
  Set<String> calendarPeriods(Granularity scale, DateTime date) {
    final key = scale.periodKeyForDate(date);
    final span = scale.tryParsePeriodRange(key)!;
    return {
      key,
      if (scale == Granularity.year)
        for (int m = 1; m <= 12; m++)
          Granularity.month.periodKeyForDate(DateTime(date.year, m))
      else if (scale != Granularity.day)
        for (
          int day = 0;
          day < (scale == Granularity.week ? 7 : span.end.day);
          day++
        )
          PeriodKeyUtils.formatDayKey(
            DateTime(span.start.year, span.start.month, span.start.day + day),
          ),
    };
  }

  Set<String> periodsForMonth(DateTime selected) {
    final weeks = weeksForMonth(selected);
    return {
      PeriodKeyUtils.formatYearKey(selected),
      PeriodKeyUtils.formatMonthKey(selected),
      ...weeks.keys,
      ...weeks.values.expand((v) => v),
    };
  }

  /// A month is a viewing window. An ISO week can occur in two adjacent
  /// months. A day never leaks outside the month, even under a shared week.
  TreeProjection time(
    PlanningSnapshot data,
    DateTime selected, {
    bool showHistory = true,
    Iterable<PlanRecord>? records,
  }) {
    final yearKey = PeriodKeyUtils.formatYearKey(selected);
    final monthKey = PeriodKeyUtils.formatMonthKey(selected);
    final weeks = weeksForMonth(selected);
    final keys = {
      yearKey,
      monthKey,
      ...weeks.keys,
      ...weeks.values.expand((v) => v),
    };
    final tasks = <String, List<TaskItem>>{};
    final history = <String, List<TreeDisplayNode>>{};
    for (final task in data.tasks.values) {
      if (keys.contains(task.periodKey)) {
        (tasks[task.periodKey] ??= []).add(task);
      }
    }
    if (showHistory) {
      for (final event in records ?? data.history) {
        if (!keys.contains(event.origin)) continue;
        final task = data.tasks[event.taskId];
        if (task == null) continue;
        (history[event.origin] ??= []).add(
          TreeDisplayNode(
            nodeId: 'record:${event.id}',
            kind: DisplayKind.history,
            record: event,
            title: event.title,
            period: event.origin,
            scale: task.granularity,
          ),
        );
      }
    }
    List<TreeDisplayNode> contents(String key) => [
      if (tasks[key] case final items?)
        ...(items..sort(_order)).map(
          (t) => TreeDisplayNode.current(t, const [], data),
        ),
      ...?history[key],
    ];
    TreeDisplayNode bucket(
      Granularity scale,
      String key,
      List<TreeDisplayNode> children,
    ) {
      final span = scale.tryParsePeriodRange(key)!;
      String md(DateTime d) => '${d.month}/${d.day}';
      final title = switch (scale) {
        Granularity.year => '$key 年',
        Granularity.month => '${span.start.year} 年 ${span.start.month} 月',
        Granularity.week => key,
        Granularity.day =>
          '${md(span.start)}  周${'一二三四五六日'[span.start.weekday - 1]}',
      };
      return TreeDisplayNode(
        nodeId: 'period:$key',
        kind: DisplayKind.period,
        title: title,
        scale: scale,
        period: key,
        children: children,
      );
    }

    final monthItems = contents(monthKey);
    for (final entry in weeks.entries) {
      final weekItems = contents(entry.key);
      for (final key in entry.value) {
        final items = contents(key);
        if (items.isNotEmpty) {
          weekItems.add(bucket(Granularity.day, key, items));
        }
      }
      if (weekItems.isNotEmpty) {
        monthItems.add(bucket(Granularity.week, entry.key, weekItems));
      }
    }
    final yearItems = contents(yearKey);
    return TreeProjection([
      if (yearItems.isNotEmpty) bucket(Granularity.year, yearKey, yearItems),
      bucket(Granularity.month, monthKey, monthItems),
    ]);
  }

  /// Keep a cross-month week or an annual goal in the current window when possible.
  DateTime monthFor(Granularity scale, String period, DateTime preferred) {
    final span = scale.tryParsePeriodRange(period)!;
    final start = DateTime(preferred.year, preferred.month);
    final end = DateTime(preferred.year, preferred.month + 1, 0);
    if (!span.start.isAfter(end) && !span.end.isBefore(start)) return start;
    return DateTime(span.start.year, span.start.month);
  }
}
