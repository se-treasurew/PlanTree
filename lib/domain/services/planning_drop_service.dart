import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import '../models/task_parent.dart';

/// On a goal tree a drop changes attribution only. On a time tree only
/// equally granular calendar buckets can supply a new period.
class PlanningDropService {
  const PlanningDropService();

  TaskParent? parentFor(
    PlanningSnapshot data,
    TaskItem source,
    TreeDisplayNode node,
  ) {
    if (data.tasks[source.id] != source || source.isDeleted) return null;
    final TaskParent next;
    if (node.kind == DisplayKind.independent) {
      next = const TaskParent.independent();
    } else if (node.goal case final goal?) {
      if (data.goals[goal.id] != goal || !goal.canAddTasks) return null;
      next = TaskParent.goal(goal.id);
    } else if (node.task case final parent?) {
      if (data.tasks[parent.id] != parent ||
          !parent.granularity.canBeParentOf(source.granularity) ||
          data.archiveSource(parent) != null) {
        return null;
      }
      next = TaskParent.task(parent.id);
    } else {
      return null;
    }
    return next == source.parent ? null : next;
  }

  String? periodFor(
    PlanningSnapshot data,
    TaskItem source,
    TreeDisplayNode node,
  ) {
    if (!source.isTodo ||
        data.tasks[source.id] != source ||
        (node.kind != DisplayKind.period && node.kind != DisplayKind.task) ||
        node.scale != source.granularity ||
        node.period == source.periodKey) {
      return null;
    }
    return node.period;
  }
}
