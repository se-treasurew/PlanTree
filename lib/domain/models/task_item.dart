import 'granularity.dart';
import 'task_color.dart';
import 'task_parent.dart';
import 'task_status.dart';

/// Sentinel object allowing [TaskItem.copyWith] to explicitly set nullable
/// fields to `null`.
const Object _unset = Object();

/// Immutable pure-Dart domain representation of a row in `tasks`.
class TaskItem {
  const TaskItem({
    required this.id,
    required this.title,
    this.note,
    this.color,
    this.parentId,
    this.goalId,
    this.planRevisionId,
    this.archivedAtUtcMs,
    required this.granularity,
    required this.periodKey,
    required this.originalPeriodKey,
    this.deferCount = 0,
    this.startMinute,
    this.endMinute,
    this.remindOffsetMinutes,
    this.notifiedAtUtcMs,
    this.status = TaskStatus.todo,
    this.sortOrder = 0.0,
    required this.createdAtUtcMs,
    required this.updatedAtUtcMs,
    this.completedAtUtcMs,
    this.deletedAtUtcMs,
  }) : assert(parentId == null || goalId == null);

  final String id;
  final String title;
  final String? note;
  final TaskColor? color;
  final String? parentId;
  final String? goalId;
  final String? planRevisionId;
  final int? archivedAtUtcMs;
  bool get isArchived => archivedAtUtcMs != null;
  TaskParent get parent =>
      TaskParent.fromIds(parentId: parentId, goalId: goalId);
  final Granularity granularity;
  final String periodKey;
  final String originalPeriodKey;
  final int deferCount;
  final int? startMinute;
  final int? endMinute;
  final int? remindOffsetMinutes;
  final int? notifiedAtUtcMs;
  final TaskStatus status;
  final double sortOrder;
  final int createdAtUtcMs;
  final int updatedAtUtcMs;
  final int? completedAtUtcMs;
  final int? deletedAtUtcMs;

  bool get isScheduled => startMinute != null && endMinute != null;
  bool get hasReminder => isScheduled && remindOffsetMinutes != null;
  bool get isDeleted => deletedAtUtcMs != null;
  bool get isTodo => status == TaskStatus.todo;
  bool get isDone => status == TaskStatus.done;
  bool get isCancelled => status == TaskStatus.cancelled;

  /// Compares the fields that can invalidate a pending schedule adjustment.
  bool hasSameSchedulingState(TaskItem other) =>
      id == other.id &&
      periodKey == other.periodKey &&
      status == other.status &&
      startMinute == other.startMinute &&
      endMinute == other.endMinute &&
      remindOffsetMinutes == other.remindOffsetMinutes &&
      deletedAtUtcMs == other.deletedAtUtcMs;

  DateTime get createdAtUtc =>
      DateTime.fromMillisecondsSinceEpoch(createdAtUtcMs, isUtc: true);
  DateTime get updatedAtUtc =>
      DateTime.fromMillisecondsSinceEpoch(updatedAtUtcMs, isUtc: true);
  DateTime? get completedAtUtc => completedAtUtcMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(completedAtUtcMs!, isUtc: true);
  DateTime? get deletedAtUtc => deletedAtUtcMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(deletedAtUtcMs!, isUtc: true);
  DateTime? get notifiedAtUtc => notifiedAtUtcMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(notifiedAtUtcMs!, isUtc: true);

  TaskItem copyWith({
    String? id,
    String? title,
    Object? note = _unset,
    Object? color = _unset,
    Object? parentId = _unset,
    Object? goalId = _unset,
    Object? planRevisionId = _unset,
    Object? archivedAtUtcMs = _unset,
    Granularity? granularity,
    String? periodKey,
    String? originalPeriodKey,
    int? deferCount,
    Object? startMinute = _unset,
    Object? endMinute = _unset,
    Object? remindOffsetMinutes = _unset,
    Object? notifiedAtUtcMs = _unset,
    TaskStatus? status,
    double? sortOrder,
    int? createdAtUtcMs,
    int? updatedAtUtcMs,
    Object? completedAtUtcMs = _unset,
    Object? deletedAtUtcMs = _unset,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      note: identical(note, _unset) ? this.note : note as String?,
      color: identical(color, _unset) ? this.color : color as TaskColor?,
      parentId: identical(parentId, _unset)
          ? this.parentId
          : parentId as String?,
      goalId: identical(goalId, _unset) ? this.goalId : goalId as String?,
      planRevisionId: identical(planRevisionId, _unset)
          ? this.planRevisionId
          : planRevisionId as String?,
      archivedAtUtcMs: identical(archivedAtUtcMs, _unset)
          ? this.archivedAtUtcMs
          : archivedAtUtcMs as int?,
      granularity: granularity ?? this.granularity,
      periodKey: periodKey ?? this.periodKey,
      originalPeriodKey: originalPeriodKey ?? this.originalPeriodKey,
      deferCount: deferCount ?? this.deferCount,
      startMinute: identical(startMinute, _unset)
          ? this.startMinute
          : startMinute as int?,
      endMinute: identical(endMinute, _unset)
          ? this.endMinute
          : endMinute as int?,
      remindOffsetMinutes: identical(remindOffsetMinutes, _unset)
          ? this.remindOffsetMinutes
          : remindOffsetMinutes as int?,
      notifiedAtUtcMs: identical(notifiedAtUtcMs, _unset)
          ? this.notifiedAtUtcMs
          : notifiedAtUtcMs as int?,
      status: status ?? this.status,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAtUtcMs: createdAtUtcMs ?? this.createdAtUtcMs,
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
      completedAtUtcMs: identical(completedAtUtcMs, _unset)
          ? this.completedAtUtcMs
          : completedAtUtcMs as int?,
      deletedAtUtcMs: identical(deletedAtUtcMs, _unset)
          ? this.deletedAtUtcMs
          : deletedAtUtcMs as int?,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TaskItem &&
            id == other.id &&
            title == other.title &&
            note == other.note &&
            color == other.color &&
            parentId == other.parentId &&
            goalId == other.goalId &&
            planRevisionId == other.planRevisionId &&
            archivedAtUtcMs == other.archivedAtUtcMs &&
            granularity == other.granularity &&
            periodKey == other.periodKey &&
            originalPeriodKey == other.originalPeriodKey &&
            deferCount == other.deferCount &&
            startMinute == other.startMinute &&
            endMinute == other.endMinute &&
            remindOffsetMinutes == other.remindOffsetMinutes &&
            notifiedAtUtcMs == other.notifiedAtUtcMs &&
            status == other.status &&
            sortOrder == other.sortOrder &&
            createdAtUtcMs == other.createdAtUtcMs &&
            updatedAtUtcMs == other.updatedAtUtcMs &&
            completedAtUtcMs == other.completedAtUtcMs &&
            deletedAtUtcMs == other.deletedAtUtcMs);
  }

  @override
  int get hashCode => Object.hashAll([
    archivedAtUtcMs,
    id,
    title,
    note,
    color,
    parent,
    planRevisionId,
    granularity,
    periodKey,
    originalPeriodKey,
    deferCount,
    startMinute,
    endMinute,
    remindOffsetMinutes,
    notifiedAtUtcMs,
    status,
    sortOrder,
    createdAtUtcMs,
    updatedAtUtcMs,
    completedAtUtcMs,
    deletedAtUtcMs,
  ]);

  @override
  String toString() {
    return 'TaskItem(id: $id, title: $title, granularity: $granularity, '
        'periodKey: $periodKey, status: $status)';
  }
}
