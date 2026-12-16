import '../../core/utils/period_key_utils.dart';
import '../models/domain_exception.dart';
import '../models/granularity.dart';
import '../models/plan_event.dart';
import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import '../models/task_status.dart';
import 'task_lifecycle_service.dart';

/// One short-lived index per read. The same date can occur in many revisions.
/// Keep the scale in the key so a valid day can never validate a week field.
final class PlanPeriodIndex {
  final _ranges = <(Granularity, String), LocalDateRange?>{};

  LocalDateRange? range(Granularity scale, String key) =>
      _ranges.putIfAbsent((scale, key), () => scale.tryParsePeriodRange(key));
}

/// Translate business mutations into immutable facts, never reverse-engineer
/// a timeline from a task's original period and deferral count.
class PlanHistoryService {
  const PlanHistoryService();
  static const _lifecycle = TaskLifecycleService();

  String actionFor(TaskItem before, TaskItem after, DateTime localDay) {
    if (after.isDeleted) return 'delete';
    if (before.isArchived != after.isArchived) {
      return after.isArchived ? 'archive' : 'unarchive';
    }
    if (before.status != after.status) {
      if (after.isTodo) return 'reopen';
      if (after.isCancelled) return 'cancel';
      return _lifecycle.isOverdue(before, localDay) ? 'catch_up' : 'complete';
    }
    if (before.periodKey != after.periodKey) {
      return after.deferCount > before.deferCount ? 'defer' : 'reschedule';
    }
    if (scheduleOf(before) != scheduleOf(after)) return 'schedule';
    if (before.parent != after.parent) return 'reparent';
    return 'edit';
  }

  PlanEvent revision({
    required String id,
    required String operationId,
    required TaskItem? before,
    required TaskItem after,
    required List<String> path,
    required List<String> nextPath,
    required DateTime now,
    String? action,
  }) {
    final original = before ?? after;
    final day = now.toLocal();
    return PlanEvent(
      id: id,
      operationId: operationId,
      taskId: after.id,
      previousId: before?.planRevisionId,
      action:
          action ?? (before == null ? 'create' : actionFor(before, after, day)),
      occurredAtUtcMs: now.millisecondsSinceEpoch,
      localDay: PeriodKeyUtils.formatDayKey(day),
      title: original.title,
      parentPath: path,
      afterTitle: after.title == original.title ? null : after.title,
      afterParentPath: original.parent == after.parent ? null : nextPath,
      fromPeriod: original.periodKey,
      toPeriod: after.periodKey,
      beforeSchedule: scheduleOf(original),
      afterSchedule: scheduleOf(after),
      beforeStatus: original.status,
      afterStatus: after.status,
      beforeArchivedAt: original.archivedAtUtcMs,
      afterArchivedAt: after.archivedAtUtcMs,
    );
  }

  /// A calendar occurrence depends only on this revision's before-image.
  /// No need to read the entire chain to render one closed period.
  PlanRecord? occurrence(
    PlanEvent event,
    TaskItem task,
    PlanPeriodIndex periods,
  ) {
    if (event.fromPeriod == event.toPeriod) return null;
    final day = periods.range(Granularity.day, event.localDay);
    final original = periods.range(task.granularity, event.fromPeriod);
    if (day == null || original == null) {
      throw const DomainValidationException('计划历史中的日期或周期无效。');
    }
    return PlanRecord(
      id: event.id,
      taskId: task.id,
      title: event.title,
      origin: event.fromPeriod,
      destination: event.toPeriod,
      // Both boundaries are already local calendar midnights.
      wasOverdue:
          event.beforeStatus == TaskStatus.todo &&
          original.end.isBefore(day.start),
      path: event.parentPath,
      action: event.action,
      schedule: event.beforeSchedule,
    );
  }

  PlanningSnapshot snapshot({
    required Iterable<TaskItem> tasks,
    required Iterable<LongTermGoal> goals,
    required Iterable<PlanEvent> events,
    required DateTime today,
    bool isLocal = false,
    bool canRestore = false,
  }) {
    final byId = {for (final event in events) event.id: event};
    final ordered = <PlanEvent>[];
    final records = <PlanRecord>[];
    final periods = PlanPeriodIndex();
    for (final task in tasks) {
      if (task.isDeleted || task.planRevisionId == null) continue;
      // A machine clock can move backwards. Follow the revision graph.
      var id = task.planRevisionId;
      final chain = <PlanEvent>[];
      while (id != null) {
        final event = byId.remove(id);
        if (event == null || event.taskId != task.id) {
          throw const DomainValidationException('计划修订链不完整，请检查备份。');
        }
        chain.add(event);
        id = event.previousId;
      }
      for (final event in chain.reversed) {
        ordered.add(event);
        final record = occurrence(event, task, periods);
        if (record != null) records.add(record);
      }
    }
    return PlanningSnapshot(
      tasks: tasks,
      goals: goals,
      events: ordered,
      history: records,
      today: today,
      isLocal: isLocal,
      readOnly: !isLocal,
      canRestore: canRestore,
    );
  }
}
