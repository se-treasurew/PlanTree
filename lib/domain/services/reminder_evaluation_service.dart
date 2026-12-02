import '../../core/utils/minute_utils.dart';
import '../models/granularity.dart';
import '../models/task_item.dart';

/// Immutable notification payload evaluated from a due scheduled day task.
class DueReminderItem {
  const DueReminderItem({
    required this.task,
    required this.triggerLocal,
    required this.endLocal,
    required this.notificationTitle,
    required this.notificationBody,
  });

  final TaskItem task;
  final DateTime triggerLocal;
  final DateTime endLocal;
  final String notificationTitle;
  final String notificationBody;
}

/// Pure-Dart reminder eligibility & copy evaluator.
///
/// Rules (AGENTS.md §6):
/// - Only live, `TODO`, `DAY` tasks with complete schedule, non-null
///   `remindOffsetMinutes`, and `notifiedAtUtcMs == null` qualify.
/// - Trigger time is `(local task date + startMinute) - remindOffsetMinutes`,
///   naturally supporting cross-midnight early reminders (e.g. tomorrow
///   `00:10` minus `30m` -> today `23:40`).
/// - A reminder is due if and only if `triggerLocal <= localNow < endLocal`
///   (already due and the scheduled slot has not ended yet).
class ReminderEvaluationService {
  const ReminderEvaluationService();

  List<DueReminderItem> evaluateDueReminders({
    required Iterable<TaskItem> candidates,
    required DateTime localNow,
  }) => List<DueReminderItem>.unmodifiable(
    planReminders(
      candidates: candidates,
      localNow: localNow,
    ).where((DueReminderItem item) => !localNow.isBefore(item.triggerLocal)),
  );

  /// Includes eligible future reminders so a platform can schedule them even
  /// when the Flutter engine is not running.
  List<DueReminderItem> planReminders({
    required Iterable<TaskItem> candidates,
    required DateTime localNow,
  }) {
    final List<DueReminderItem> due = <DueReminderItem>[];

    for (final TaskItem task in candidates) {
      if (!_isEligibleCandidate(task)) {
        continue;
      }

      final DateTime triggerLocal;
      final DateTime endLocal;
      try {
        triggerLocal = MinuteUtils.computeReminderTriggerLocal(
          dayPeriodKey: task.periodKey,
          startMinute: task.startMinute!,
          remindOffsetMinutes: task.remindOffsetMinutes!,
        );
        endLocal = MinuteUtils.localTaskEnd(task.periodKey, task.endMinute!);
      } on FormatException {
        continue;
      } on RangeError {
        continue;
      }

      if (!localNow.isBefore(endLocal)) {
        continue;
      }

      due.add(
        DueReminderItem(
          task: task,
          triggerLocal: triggerLocal,
          endLocal: endLocal,
          notificationTitle: task.title,
          notificationBody: _formatBody(task),
        ),
      );
    }

    due.sort((DueReminderItem a, DueReminderItem b) {
      final int triggerCmp = a.triggerLocal.compareTo(b.triggerLocal);
      if (triggerCmp != 0) {
        return triggerCmp;
      }
      final int endCmp = a.endLocal.compareTo(b.endLocal);
      if (endCmp != 0) {
        return endCmp;
      }
      return a.task.id.compareTo(b.task.id);
    });

    return List<DueReminderItem>.unmodifiable(due);
  }

  bool _isEligibleCandidate(TaskItem task) {
    return !task.isDeleted &&
        task.isTodo &&
        task.granularity == Granularity.day &&
        task.isScheduled &&
        task.remindOffsetMinutes != null &&
        task.remindOffsetMinutes! >= 0 &&
        task.notifiedAtUtcMs == null;
  }

  String _formatBody(TaskItem task) {
    final String startText = MinuteUtils.formatMinuteOfDay(task.startMinute!);
    final String endText = MinuteUtils.formatMinuteOfDay(task.endMinute!);
    final int offset = task.remindOffsetMinutes!;
    final String offsetLabel = offset == 0 ? '准点提醒' : '提前 $offset 分钟提醒';
    return '${task.periodKey} $startText–$endText · $offsetLabel';
  }
}
