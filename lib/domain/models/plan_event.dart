import 'task_item.dart';
import 'task_status.dart';

typedef PlanSchedule = ({int? start, int? end, int? remind});

PlanSchedule scheduleOf(TaskItem task) => (
  start: task.startMinute,
  end: task.endMinute,
  remind: task.remindOffsetMinutes,
);

/// Append-only task revision. A V2 task starts without a revision.
final class PlanEvent {
  PlanEvent({
    required this.id,
    required this.taskId,
    required this.previousId,
    this.operationId,
    this.afterTitle,
    List<String>? afterParentPath,
    this.beforeArchivedAt,
    this.afterArchivedAt,
    required this.action,
    required this.occurredAtUtcMs,
    required this.localDay,
    required this.title,
    required List<String> parentPath,
    required this.fromPeriod,
    required this.toPeriod,
    required this.beforeSchedule,
    required this.afterSchedule,
    required this.beforeStatus,
    required this.afterStatus,
  }) : parentPath = List.unmodifiable(parentPath),
       afterParentPath = afterParentPath == null
           ? null
           : List.unmodifiable(afterParentPath);

  final String id;
  final String taskId;
  final String? previousId;
  final String? operationId;
  final String? afterTitle;
  final List<String>? afterParentPath;
  final int? beforeArchivedAt;
  final int? afterArchivedAt;
  final String action;
  final int occurredAtUtcMs;
  final String localDay;
  final String title;
  final List<String> parentPath;
  final String fromPeriod;
  final String toPeriod;
  final PlanSchedule beforeSchedule;
  final PlanSchedule afterSchedule;
  final TaskStatus beforeStatus;
  final TaskStatus afterStatus;
}
