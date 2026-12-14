import 'domain_exception.dart';

/// Only direct attribution is stored. Descendants inherit the goal via the path.
final class TaskParent {
  const TaskParent.independent() : taskId = null, goalId = null;
  const TaskParent.task(String id) : taskId = id, goalId = null;
  const TaskParent.goal(String id) : goalId = id, taskId = null;

  factory TaskParent.fromIds({String? parentId, String? goalId}) {
    if (parentId != null && goalId != null) {
      throw const InvalidParentRelationException('一项任务只能选择一个直接上级。');
    }
    if (parentId != null) return TaskParent.task(parentId);
    if (goalId != null) return TaskParent.goal(goalId);
    return const TaskParent.independent();
  }

  final String? taskId;
  final String? goalId;

  bool get isIndependent => taskId == null && goalId == null;

  @override
  bool operator ==(Object other) =>
      other is TaskParent && other.taskId == taskId && other.goalId == goalId;

  @override
  int get hashCode => Object.hash(taskId, goalId);
}
