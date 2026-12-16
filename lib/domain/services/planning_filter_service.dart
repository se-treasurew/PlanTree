import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import 'task_lifecycle_service.dart';

enum PlanningFilter {
  all('全部'),
  todo('仅待办'),
  overdue('仅逾期'),
  deferred('本期顺延'),
  linked('有关联'),
  done('已完成'),
  archived('已归档');

  const PlanningFilter(this.label);
  final String label;
}

typedef PlanningMatches = ({TreeProjection tree, Set<String> taskIds});

/// Filter current work, retaining only the paths needed to reach each hit.
/// A historical visit, goal or calendar bucket can never add an actionable task.
class PlanningFilterService {
  const PlanningFilterService();

  PlanningMatches apply(
    TreeProjection source,
    PlanningSnapshot data,
    PlanningFilter filter, {
    required DateTime date,
    String? revealTaskId,
  }) {
    const lifecycle = TaskLifecycleService();
    final ids = <String>{};
    final parents = filter == PlanningFilter.linked
        ? {for (final t in data.tasks.values) ?t.parentId}
        : const <String>{};
    bool matches(TaskItem t) => switch (filter) {
      PlanningFilter.all => true,
      PlanningFilter.todo => t.isTodo,
      PlanningFilter.overdue => lifecycle.isOverdue(t, data.today),
      PlanningFilter.deferred => lifecycle.isDeferredInto(t, date),
      PlanningFilter.linked =>
        !t.parent.isIndependent || parents.contains(t.id),
      PlanningFilter.done => t.isDone,
      PlanningFilter.archived => data.archiveSource(t) != null,
    };
    if (filter == PlanningFilter.all) {
      for (final n in source.nodes) {
        if (n.task case final t?) ids.add(t.id);
      }
      return (tree: source, taskIds: Set.unmodifiable(ids));
    }
    TreeDisplayNode? keep(TreeDisplayNode node) {
      final children = node.children.map(keep).nonNulls.toList();
      final task = node.task;
      if (task != null && matches(task)) {
        ids.add(task.id);
      } else if (children.isEmpty &&
          !(task != null && task.id == revealTaskId) &&
          !(filter == PlanningFilter.archived &&
              node.goal?.isArchived == true)) {
        return null;
      }
      return TreeDisplayNode(
        nodeId: node.nodeId,
        kind: node.kind,
        title: node.title,
        task: node.task,
        goal: node.goal,
        period: node.period,
        scale: node.scale,
        archivedBy: node.archivedBy,
        previous: node.previous,
        pendingBelow: node.pendingBelow,
        children: children,
      );
    }

    final tree = TreeProjection(source.roots.map(keep).nonNulls);
    return (tree: tree, taskIds: Set.unmodifiable(ids));
  }
}
