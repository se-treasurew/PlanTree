import '../models/granularity.dart';
import '../models/schedule_overlap.dart';
import '../models/task_color.dart';
import '../models/task_item.dart';
import '../models/task_parent.dart';
import '../models/task_status.dart';

/// Sentinel allowing [UpdateTaskInput] to distinguish "unchanged" from
/// "explicitly set to null".
const Object unsetField = Object();

/// Input payload for creating a new task.
class CreateTaskInput {
  const CreateTaskInput({
    required this.title,
    this.note,
    this.color,
    this.parentId,
    this.goalId,
    required this.granularity,
    required this.periodKey,
    this.startMinute,
    this.endMinute,
    this.remindOffsetMinutes,
  });

  final String title;
  final String? note;
  final TaskColor? color;
  final String? parentId;
  final String? goalId;

  TaskParent get parent =>
      TaskParent.fromIds(parentId: parentId, goalId: goalId);
  final Granularity granularity;
  final String periodKey;
  final int? startMinute;
  final int? endMinute;
  final int? remindOffsetMinutes;
}

/// Input payload for updating mutable fields of an existing task.
/// `granularity` is intentionally absent because it is immutable after creation.
class UpdateTaskInput {
  const UpdateTaskInput({
    required this.taskId,
    this.title,
    this.note = unsetField,
    this.color = unsetField,
    this.parentId = unsetField,
    this.parent,
    this.expectedParent,
    this.periodKey,
    this.startMinute = unsetField,
    this.endMinute = unsetField,
    this.remindOffsetMinutes = unsetField,
    this.clearSchedule = false,
    this.expectedSchedule,
    this.expectedParentId = unsetField,
  });

  final String taskId;
  final String? title;
  final Object? note;

  /// [TaskColor] selects a marker, null clears it, and [unsetField] keeps it.
  final Object? color;
  final Object? parentId;

  /// A complete V3 attribution change, including explicit detachment.
  final TaskParent? parent;
  final TaskParent? expectedParent;
  final String? periodKey;
  final Object? startMinute;
  final Object? endMinute;
  final Object? remindOffsetMinutes;

  /// Convenience flag that atomically clears `start_minute`, `end_minute`,
  /// `remind_offset_minutes`, and `notified_at`.
  final bool clearSchedule;

  /// If set, validates the task's original scheduling state before updating.
  final TaskItem? expectedSchedule;

  /// Requires the task's current parent to match before updating. A null value
  /// requires a root task. [unsetField] leaves the current parent unchecked.
  final Object? expectedParentId;
}

/// Abstract data access contract for tasks (Local-First SQLite in V1.0,
/// sync-ready boundary for V1.5).
abstract class TaskRepository {
  Stream<List<TaskItem>> watchByPeriod(
    Granularity granularity,
    String periodKey,
  );

  Future<List<TaskItem>> getByPeriod(Granularity granularity, String periodKey);

  Future<TaskItem?> getById(String id, {bool includeDeleted = false});

  Stream<List<TaskItem>> watchAllLive();

  Future<List<TaskItem>> getAllLive();

  Stream<List<TaskItem>> watchOverdueDayTasks(DateTime localToday);

  Future<List<TaskItem>> getOverdueDayTasks(DateTime localToday);

  /// Queries live `TODO` DAY tasks that have complete schedule + reminder
  /// offset and `notified_at IS NULL` within a period range covering
  /// cross-midnight early reminders around [localNow].
  Future<List<TaskItem>> getPendingReminderCandidates(DateTime localNow);

  /// Interactive scheduling callers opt into overlap confirmation. A refused
  /// attempt leaves the task unchanged and throws a [ScheduleOverlapException].
  Future<TaskItem> createTask(
    CreateTaskInput input, {
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  });

  Future<TaskItem> updateTask(
    UpdateTaskInput input, {
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  });

  Future<TaskItem> deferTask({
    required String taskId,
    required String targetPeriodKey,
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  });

  Future<TaskItem> setTaskStatus({
    required String taskId,
    required TaskStatus status,
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  });

  Future<TaskItem> reparentTask({
    required String taskId,
    required String? newParentId,
  });

  Future<TaskItem> reorderTask({
    required String taskId,
    double? beforeSortOrder,
    double? afterSortOrder,
  });

  Future<TaskItem> copyTaskToPeriod({
    required String sourceTaskId,
    required String targetPeriodKey,
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  });

  Future<int> countDirectLiveChildren(String parentId);

  /// Single-transaction soft delete: detaches all surviving direct children
  /// (`parent_id = NULL` + bumps their `updated_at`), then writes parent's
  /// `deleted_at` and `updated_at`.
  Future<int> softDeleteTask(String taskId);

  /// Writes ONLY `notified_at` (never modifying business `updated_at`) if and
  /// only if the task is still live, `TODO`, `notified_at IS NULL`, and matches
  /// the exact schedule parameters scanned. Returns `true` if updated.
  Future<bool> markNotifiedIfScheduleMatches({
    required String taskId,
    required String expectedPeriodKey,
    required int expectedStartMinute,
    required int expectedRemindOffsetMinutes,
    required DateTime notifiedAtUtc,
  });

  /// Exports versioned JSON backup (`{ "format_version": 1, "tasks": [...] }`)
  /// including soft-deleted tasks and excluding `notified_at` and settings.
  Future<Map<String, dynamic>> exportBackupPayload();

  /// Restores tasks from a versioned backup payload inside a single atomic
  /// transaction. Allowed ONLY when `tasks` table is completely empty
  /// (including soft-deleted rows). Inserts in `granularity DESC` order.
  Future<int> restoreFromBackupPayload(Map<String, dynamic> payload);
}
