import '../models/plan_batch.dart';
import '../models/plan_event.dart';
import '../models/planning_snapshot.dart';
import '../models/schedule_overlap.dart';
import '../models/task_color.dart';
import '../models/task_item.dart';
import '../models/task_parent.dart';
import '../models/task_status.dart';
import 'task_repository.dart';

enum GoalAction { complete, reopen, archive, unarchive, delete }

/// The writable local workspace. Account and read-only sources have no access.
abstract interface class PlanningRepository {
  Future<PlanningSnapshot> load();
  Future<LongTermGoal> saveGoal({
    LongTermGoal? previous,
    required String title,
    String? note,
    TaskColor? color,
  });
  Future<void> changeGoal(LongTermGoal goal, GoalAction action);
  Future<TaskItem> createTask(
    CreateTaskInput input, {
    ScheduleOverlapApproval? approval,
  });
  Future<TaskItem> copyTask(
    TaskItem task,
    String period, {
    ScheduleOverlapApproval? approval,
  });
  Future<void> schedule(
    TaskItem task,
    PlanSchedule schedule, {
    ScheduleOverlapApproval? approval,
  });

  /// Returns null for a repeated operation id, even after restarting.
  Future<PlanReceipt?> apply(
    PlanBatch plan, {
    List<ScheduleOverlapApproval> approvals = const [],
  });
  Future<void> undo(
    PlanReceipt receipt, {
    List<ScheduleOverlapApproval> approvals = const [],
  });
  Future<void> editTask(
    TaskItem task, {
    required String title,
    String? note,
    TaskColor? color,
  });
  Future<void> reparent(TaskItem task, TaskParent target);
  Future<void> changeStatus(TaskItem task, TaskStatus status);
  Future<void> deleteTask(TaskItem task);
  Future<Map<String, dynamic>> exportBackup();
  Future<int> restore(Map<String, dynamic> payload);
}
