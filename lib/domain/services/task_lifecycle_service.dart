import '../../core/utils/minute_utils.dart';
import '../../core/utils/period_key_utils.dart';
import '../models/domain_exception.dart';
import '../models/granularity.dart';
import '../models/overdue_day_page.dart';
import '../models/task_item.dart';
import '../models/task_status.dart';

/// Result of computing a midpoint `sort_order` between two neighbors.
class SortOrderCalculation {
  const SortOrderCalculation({
    required this.sortOrder,
    required this.needsRebalance,
  });

  final double sortOrder;
  final bool needsRebalance;
}

/// Pure-Dart domain rules for task validation, overdue evaluation, progressive
/// 3-day overdue pagination, deferring, completion/cancellation, copying, and
/// fractional `sort_order` maintenance.
class TaskLifecycleService {
  const TaskLifecycleService();

  static const int initialOverdueWindowDays = 3;
  static const int expansionOverdueWindowDays = 7;
  static const double sortOrderStep = 1024.0;
  static const double minSortOrderGap = 1e-6;

  String validateAndNormalizeTitle(String rawTitle) {
    final String trimmed = rawTitle.trim();
    if (trimmed.isEmpty) {
      throw const DomainValidationException('任务标题不能为空。');
    }
    return trimmed;
  }

  void validatePeriodKey(String periodKey, Granularity granularity) {
    if (!granularity.isValidPeriodKey(periodKey)) {
      throw DomainValidationException(
        '周期 "$periodKey" 不符合 ${granularity.label} 任务格式要求。',
      );
    }
  }

  void validateSchedule({
    required Granularity granularity,
    required int? startMinute,
    required int? endMinute,
    required int? remindOffsetMinutes,
  }) {
    final String? error = MinuteUtils.validateSchedule(
      isDayTask: granularity == Granularity.day,
      startMinute: startMinute,
      endMinute: endMinute,
      remindOffsetMinutes: remindOffsetMinutes,
    );
    if (error != null) {
      throw DomainValidationException(error);
    }
  }

  /// Returns `true` when [task] is live, still `TODO`, and its current period
  /// ended strictly before [localNow]'s local calendar day.
  bool isOverdue(TaskItem task, DateTime localNow) {
    if (task.isDeleted || !task.isTodo) {
      return false;
    }
    final LocalDateRange? range = task.granularity.tryParsePeriodRange(
      task.periodKey,
    );
    if (range == null) {
      return false;
    }
    return PeriodKeyUtils.isRangeEnded(range, localNow);
  }

  /// All open goals of a scale, newest overdue period first. Day View keeps
  /// its own progressive three-day window.
  List<TaskItem> overdueForPeriod(
    Iterable<TaskItem> tasks, {
    required Granularity granularity,
    required DateTime localToday,
  }) {
    final overdue =
        tasks
            .where(
              (task) =>
                  task.granularity == granularity &&
                  isOverdue(task, localToday),
            )
            .toList()
          ..sort((a, b) {
            final order = b.periodKey.compareTo(a.periodKey);
            return order != 0 ? order : comparePeriodTasks(a, b);
          });
    return List.unmodifiable(overdue);
  }

  /// A deferral belongs to its destination, even under a cross-period parent.
  bool isDeferredInto(TaskItem task, DateTime date) =>
      !task.isDeleted &&
      task.deferCount > 0 &&
      task.periodKey == task.granularity.periodKeyForDate(date);

  /// A shortcut on an old goal should catch up in a single action.
  String suggestedDeferTarget(TaskItem task, DateTime localToday) =>
      isOverdue(task, localToday)
      ? task.granularity.periodKeyForDate(localToday)
      : task.granularity.shiftPeriodKey(task.periodKey, 1);

  /// Builds Day View's progressive overdue page from all overdue DAY tasks.
  ///
  /// - `expansionSteps == 0`: displays `[today - 3d, today - 1d]`.
  /// - Each additional step advances to the next earlier overdue task date and
  ///   includes an effective 7-day window `[anchor - 6d, anchor]` so empty weeks
  ///   never produce no-op "查看更多" clicks.
  OverdueDayPage buildOverdueDayPage(
    List<TaskItem> candidates, {
    required DateTime localToday,
    int expansionSteps = 0,
  }) {
    if (expansionSteps < 0) {
      throw const DomainValidationException('逾期展开步数不能为负数。');
    }
    final DateTime today = PeriodKeyUtils.dateOnly(localToday);
    final DateTime todayUtc = DateTime.utc(today.year, today.month, today.day);

    final Map<String, List<TaskItem>> byDay = <String, List<TaskItem>>{};
    final Map<String, DateTime> parsedDateByKey = <String, DateTime>{};

    for (final TaskItem task in candidates) {
      if (task.isDeleted ||
          !task.isTodo ||
          task.granularity != Granularity.day) {
        continue;
      }
      final DateTime? taskDate = PeriodKeyUtils.tryParseDayKey(task.periodKey);
      if (taskDate == null || !taskDate.isBefore(today)) {
        continue;
      }
      byDay.putIfAbsent(task.periodKey, () => <TaskItem>[]).add(task);
      parsedDateByKey[task.periodKey] = taskDate;
    }

    final List<String> sortedKeysDesc = byDay.keys.toList()
      ..sort((String a, String b) => b.compareTo(a));

    final List<OverdueDayGroup> allGroups = <OverdueDayGroup>[];
    int totalCount = 0;
    int recentThreeDayCount = 0;

    final DateTime initialFloorUtc = todayUtc.subtract(
      const Duration(days: initialOverdueWindowDays),
    );
    final DateTime initialFloorLocal = DateTime(
      initialFloorUtc.year,
      initialFloorUtc.month,
      initialFloorUtc.day,
    );

    for (final String key in sortedKeysDesc) {
      final List<TaskItem> tasks = byDay[key]!..sort(comparePeriodTasks);
      final DateTime dayDate = parsedDateByKey[key]!;
      final int daysOverdue = PeriodKeyUtils.wholeDaysBetween(dayDate, today);
      totalCount += tasks.length;
      if (!dayDate.isBefore(initialFloorLocal)) {
        recentThreeDayCount += tasks.length;
      }
      allGroups.add(
        OverdueDayGroup(
          periodKey: key,
          daysOverdue: daysOverdue,
          tasks: List<TaskItem>.unmodifiable(tasks),
        ),
      );
    }

    DateTime visibleFloorLocal = initialFloorLocal;
    for (int step = 0; step < expansionSteps; step++) {
      DateTime? nextOlderAnchor;
      for (final OverdueDayGroup group in allGroups) {
        final DateTime dayDate = parsedDateByKey[group.periodKey]!;
        if (dayDate.isBefore(visibleFloorLocal)) {
          nextOlderAnchor = dayDate;
          break;
        }
      }
      if (nextOlderAnchor == null) {
        break;
      }
      final DateTime anchorUtc = DateTime.utc(
        nextOlderAnchor.year,
        nextOlderAnchor.month,
        nextOlderAnchor.day,
      );
      final DateTime expandedFloorUtc = anchorUtc.subtract(
        const Duration(days: expansionOverdueWindowDays - 1),
      );
      visibleFloorLocal = DateTime(
        expandedFloorUtc.year,
        expandedFloorUtc.month,
        expandedFloorUtc.day,
      );
    }

    final List<OverdueDayGroup> visibleGroups = allGroups
        .where(
          (OverdueDayGroup g) =>
              !parsedDateByKey[g.periodKey]!.isBefore(visibleFloorLocal),
        )
        .toList();

    int visibleTaskCount = 0;
    for (final OverdueDayGroup group in visibleGroups) {
      visibleTaskCount += group.tasks.length;
    }

    final int remaining = totalCount - visibleTaskCount;
    return OverdueDayPage(
      groups: List<OverdueDayGroup>.unmodifiable(visibleGroups),
      visibleTaskCount: visibleTaskCount,
      recentThreeDayCount: recentThreeDayCount,
      totalOverdueCount: totalCount,
      hasMoreEarlier: remaining > 0,
      earlierRemainingCount: remaining,
      expansionSteps: expansionSteps,
    );
  }

  /// Prepares an explicit forward deferral.
  ///
  /// Preserves `originalPeriodKey` and `parentId`, increments `deferCount`,
  /// and resets `notifiedAtUtcMs` so rescheduled reminders can trigger cleanly.
  TaskItem prepareDefer(
    TaskItem task, {
    required String targetPeriodKey,
    required double targetSortOrder,
    required DateTime nowUtc,
  }) {
    if (task.isDeleted) {
      throw TaskNotFoundException(task.id);
    }
    validatePeriodKey(targetPeriodKey, task.granularity);
    final int cmp = task.granularity.comparePeriodKeys(
      targetPeriodKey,
      task.periodKey,
    );
    if (cmp <= 0) {
      throw InvalidPeriodTransitionException(
        '显式顺延目标周期（$targetPeriodKey）必须严格晚于当前周期（${task.periodKey}）。',
      );
    }

    return task.copyWith(
      periodKey: targetPeriodKey,
      deferCount: task.deferCount + 1,
      sortOrder: targetSortOrder,
      notifiedAtUtcMs: null,
      updatedAtUtcMs: nowUtc.toUtc().millisecondsSinceEpoch,
    );
  }

  /// Applies status transitions while maintaining the `completed_at` invariant:
  /// entering `DONE` records actual completion time (without altering
  /// `periodKey` or `deferCount`); leaving `DONE` clears `completed_at`.
  TaskItem prepareStatusChange(
    TaskItem task, {
    required TaskStatus newStatus,
    required DateTime nowUtc,
  }) {
    if (task.isDeleted) {
      throw TaskNotFoundException(task.id);
    }
    final int nowMs = nowUtc.toUtc().millisecondsSinceEpoch;
    final int? completedAtMs = newStatus == TaskStatus.done ? nowMs : null;

    return task.copyWith(
      status: newStatus,
      completedAtUtcMs: completedAtMs,
      updatedAtUtcMs: nowMs,
    );
  }

  /// Creates a detached copy targeting [targetPeriodKey] of the same
  /// granularity with fresh UUIDv7, reset lifecycle/audit fields, and
  /// inherited content/schedule/valid parent link.
  TaskItem prepareCopy(
    TaskItem source, {
    required String newId,
    required String targetPeriodKey,
    required double targetSortOrder,
    required bool keepParentId,
    required DateTime nowUtc,
  }) {
    if (source.isDeleted) {
      throw TaskNotFoundException(source.id);
    }
    validatePeriodKey(targetPeriodKey, source.granularity);
    final int nowMs = nowUtc.toUtc().millisecondsSinceEpoch;

    return TaskItem(
      id: newId,
      title: source.title,
      note: source.note,
      color: source.color,
      parentId: keepParentId ? source.parentId : null,
      goalId: keepParentId ? source.goalId : null,
      granularity: source.granularity,
      periodKey: targetPeriodKey,
      originalPeriodKey: targetPeriodKey,
      deferCount: 0,
      startMinute: source.startMinute,
      endMinute: source.endMinute,
      remindOffsetMinutes: source.remindOffsetMinutes,
      notifiedAtUtcMs: null,
      status: TaskStatus.todo,
      sortOrder: targetSortOrder,
      createdAtUtcMs: nowMs,
      updatedAtUtcMs: nowMs,
      completedAtUtcMs: null,
      deletedAtUtcMs: null,
    );
  }

  /// Computes a midpoint `sort_order` between optional neighbors [before] and
  /// [after], signalling [SortOrderCalculation.needsRebalance] when precision
  /// is nearly exhausted or neighbors are not strictly ordered.
  SortOrderCalculation computeSortOrder({double? before, double? after}) {
    if (before == null && after == null) {
      return const SortOrderCalculation(
        sortOrder: sortOrderStep,
        needsRebalance: false,
      );
    }
    if (before == null) {
      return SortOrderCalculation(
        sortOrder: after! - sortOrderStep,
        needsRebalance: false,
      );
    }
    if (after == null) {
      return SortOrderCalculation(
        sortOrder: before + sortOrderStep,
        needsRebalance: false,
      );
    }

    final double gap = after - before;
    if (gap <= minSortOrderGap * 2) {
      return SortOrderCalculation(
        sortOrder: before + (gap / 2.0),
        needsRebalance: true,
      );
    }
    return SortOrderCalculation(
      sortOrder: before + (gap / 2.0),
      needsRebalance: false,
    );
  }

  /// Returns true if reminder trigger timing changed and `notified_at` must be
  /// cleared in the same update transaction.
  bool shouldResetNotification({
    required TaskItem before,
    required String nextPeriodKey,
    required int? nextStartMinute,
    required int? nextRemindOffsetMinutes,
  }) {
    return before.periodKey != nextPeriodKey ||
        before.startMinute != nextStartMinute ||
        before.remindOffsetMinutes != nextRemindOffsetMinutes;
  }

  /// Same tie-breakers as the calendar's SQLite query, including imported
  /// records whose IDs need not be in creation order.
  static int comparePeriodTasks(TaskItem a, TaskItem b) {
    final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    final int createdCmp = a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
    if (createdCmp != 0) {
      return createdCmp;
    }
    return a.id.compareTo(b.id);
  }
}
