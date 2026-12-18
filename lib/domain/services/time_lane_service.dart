import '../models/granularity.dart';
import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import 'planning_order_service.dart';
import 'planning_projection_service.dart';

typedef TimeLanes = ({TreeProjection tree, Set<String> references});

/// The month limits visible work. A connector always follows an actual task
/// relationship; neither a calendar bucket nor a goal occupies a task column.
class TimeLaneService {
  const TimeLaneService();

  TimeLanes build(
    PlanningSnapshot data, {
    required DateTime month,
    required bool onlyMonth,
    required bool keepParents,
    Iterable<PlanRecord> history = const [],
  }) {
    final periods = const PlanningProjectionService().periodsForMonth(month);
    bool matches(TaskItem task, String key) =>
        !onlyMonth ||
        (task.granularity != Granularity.year && periods.contains(key));
    TaskItem? parentOf(TaskItem child) {
      final parent = data.tasks[child.parentId];
      return parent != null &&
              parent.granularity.canBeParentOf(child.granularity)
          ? parent
          : null;
    }

    final current = <String, TaskItem>{
      for (final t in data.tasks.values)
        if (matches(t, t.periodKey)) t.id: t,
    };
    final refs = <String>{};
    void includePath(TaskItem? t) {
      if (!onlyMonth || !keepParents) return;
      while (t != null && !current.containsKey(t.id)) {
        refs.add(t.id);
        current[t.id] = t;
        t = parentOf(t);
      }
    }

    if (onlyMonth && keepParents) {
      for (final task in current.values.toList(growable: false)) {
        includePath(parentOf(task));
      }
    }
    final past = <String?, List<TreeDisplayNode>>{};
    for (final record in history) {
      final task = data.tasks[record.taskId];
      if (task == null || !matches(task, record.origin)) continue;
      // Older events contain path labels, not ancestor IDs. Never look up
      // another parent by title or attach an old visit to a changed path.
      final candidate = parentOf(task);
      final parent =
          candidate != null && _samePath(record.path, data.pathFor(task))
          ? candidate
          : null;
      includePath(parent);
      final id = current.containsKey(parent?.id) ? parent?.id : null;
      (past[id] ??= []).add(
        TreeDisplayNode(
          nodeId: 'record:${record.id}',
          kind: DisplayKind.history,
          title: record.title,
          record: record,
          period: record.origin,
          scale: task.granularity,
        ),
      );
    }

    final byParent = <String?, List<TaskItem>>{};
    for (final t in current.values) {
      final parent = parentOf(t);
      final id = current.containsKey(parent?.id) ? parent?.id : null;
      (byParent[id] ??= []).add(t);
    }
    int compare(TreeDisplayNode a, TreeDisplayNode b) {
      final level = b.scale!.dbValue.compareTo(a.scale!.dbValue);
      if (level != 0) return level;
      if (a.task != null && b.task != null) {
        return PlanningOrderService.compare(a.task!, b.task!);
      }
      final key = a.period!.compareTo(b.period!);
      if (key != 0) return key;
      if (a.task != null) return -1;
      if (b.task != null) return 1;
      return a.nodeId.compareTo(b.nodeId);
    }

    List<TreeDisplayNode> children(String? id) {
      if (!byParent.containsKey(id) && !past.containsKey(id)) return const [];
      return [
        for (final task in byParent[id] ?? const <TaskItem>[])
          TreeDisplayNode.current(task, children(task.id), data),
        ...?past[id],
      ]..sort(compare);
    }

    return (
      tree: TreeProjection(children(null)),
      references: Set<String>.unmodifiable(refs),
    );
  }

  bool _samePath(List<String> before, List<String> current) {
    if (before.length != current.length) return false;
    for (var i = 0; i < before.length; i++) {
      if (before[i] != current[i]) return false;
    }
    return true;
  }
}
