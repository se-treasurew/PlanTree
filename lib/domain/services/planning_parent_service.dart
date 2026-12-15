import '../models/granularity.dart';
import '../models/planning_snapshot.dart';
import '../models/task_parent.dart';
import 'task_relation_service.dart';

typedef ParentOption = ({
  TaskParent parent,
  String title,
  String detail,
  bool crossPeriod,
});

class PlanningParentService {
  const PlanningParentService();
  static const _relation = TaskRelationService();

  String title(PlanningSnapshot data, TaskParent parent) =>
      data.goals[parent.goalId]?.title ??
      data.tasks[parent.taskId]?.title ??
      '独立任务';

  bool isCrossPeriod(
    PlanningSnapshot data,
    TaskParent parent,
    Granularity scale,
    String period,
  ) {
    final task = data.tasks[parent.taskId];
    return task != null &&
        !_relation.isParentPeriodMatching(
          childGranularity: scale,
          childPeriodKey: period,
          parent: task,
        );
  }

  List<ParentOption> choices(
    PlanningSnapshot data, {
    required Granularity scale,
    required String period,
    required String query,
    String? childId,
  }) {
    final tasks = _relation.buildParentCandidates(
      childGranularity: scale,
      childPeriodKey: period,
      liveTasks: data.tasks.values.toList(),
      childId: childId,
      searchQuery: query,
    );
    final term = query.trim().toLowerCase();
    final result = <ParentOption>[];
    if (term.isEmpty || '独立任务'.contains(term)) {
      result.add((
        parent: const TaskParent.independent(),
        title: '独立任务',
        detail: '解除上级关联，保留下级和时间',
        crossPeriod: false,
      ));
    }
    for (final goal in data.goals.values) {
      if (!goal.canAddTasks || !goal.title.toLowerCase().contains(term)) {
        continue;
      }
      result.add((
        parent: TaskParent.goal(goal.id),
        title: goal.title,
        detail: goal.isDone ? '长期目标 · 已完成' : '长期目标',
        crossPeriod: false,
      ));
    }
    for (final entry in tasks.all) {
      final task = entry.task;
      if (data.archiveSource(task) != null) continue;
      final detail = [
        '${task.granularity.label}任务',
        task.periodKey,
        if (entry.isCrossPeriod) '跨期',
        if (!task.isTodo) task.status.label,
        ...data.pathFor(task),
      ].join(' · ');
      result.add((
        parent: TaskParent.task(task.id),
        title: task.title,
        detail: detail,
        crossPeriod: entry.isCrossPeriod,
      ));
    }
    return result;
  }
}
