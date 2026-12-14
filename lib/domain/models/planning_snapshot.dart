import 'granularity.dart';
import 'layout_tree_node.dart';
import 'task_item.dart';

/// A goal has no period. Only a task with no task parent can attach directly.
class LongTermGoal {
  const LongTermGoal(this.id, this.title);

  final String id;
  final String title;
}

/// A closed occurrence, recorded when an arrangement changed. Never an
/// actionable task. Old backups have no such facts and supply no records.
class PlanRecord {
  const PlanRecord({
    required this.id,
    required this.taskId,
    required this.title,
    required this.origin,
    required this.destination,
    required this.wasOverdue,
    required this.path,
  });

  final String id;
  final String taskId;
  final String title;
  final String origin;
  final String destination;
  final bool wasOverdue;
  final List<String> path;
}

/// Immutable inputs to both projections. No connection to a writable store.
class PlanningSnapshot {
  PlanningSnapshot({
    required Iterable<TaskItem> tasks,
    required this.today,
    this.readOnly = true,
    Iterable<LongTermGoal> goals = const [],
    Map<String, String> links = const {},
    Iterable<PlanRecord> history = const [],
  }) : tasks = Map.unmodifiable({
         for (final task in tasks)
           if (!task.isDeleted) task.id: task,
       }),
       goals = Map.unmodifiable({for (final goal in goals) goal.id: goal}),
       goalLinks = Map.unmodifiable(links),
       history = List.unmodifiable(history);

  final DateTime today;
  final bool readOnly;
  final Map<String, TaskItem> tasks;
  final Map<String, LongTermGoal> goals;
  final Map<String, String> goalLinks;
  final List<PlanRecord> history;

  late final Map<String, List<PlanRecord>> _historyByTask = _indexHistory();

  Map<String, List<PlanRecord>> _indexHistory() {
    final index = <String, List<PlanRecord>>{};
    for (final record in history) {
      (index[record.taskId] ??= []).add(record);
    }
    return index.map((id, records) => MapEntry(id, List.unmodifiable(records)));
  }

  List<PlanRecord> recordsFor(String taskId) =>
      _historyByTask[taskId] ?? const [];

  List<String> pathFor(TaskItem task) {
    final path = <String>[];
    TaskItem current = task;
    while (current.parentId != null) {
      final parent = tasks[current.parentId];
      if (parent == null ||
          !parent.granularity.canBeParentOf(current.granularity)) {
        break;
      }
      path.add(parent.title);
      current = parent;
    }
    final goal = goals[goalLinks[current.id]];
    if (goal != null) path.add(goal.title);
    return List.unmodifiable(path.reversed);
  }
}

enum TreePerspective { goal, time }

enum DisplayKind { goal, independent, period, task, history }

class TreeDisplayNode implements LayoutTreeNode<TreeDisplayNode> {
  TreeDisplayNode({
    required this.nodeId,
    required this.kind,
    required this.title,
    this.task,
    this.record,
    this.period,
    this.scale,
    this.goal,
    Iterable<TreeDisplayNode> children = const [],
  }) : children = List.unmodifiable(children);

  factory TreeDisplayNode.current(
    TaskItem task, [
    Iterable<TreeDisplayNode> children = const [],
  ]) => TreeDisplayNode(
    nodeId: 'task:${task.id}',
    kind: DisplayKind.task,
    title: task.title,
    task: task,
    period: task.periodKey,
    scale: task.granularity,
    children: children,
  );

  @override
  final String nodeId;
  @override
  final List<TreeDisplayNode> children;
  final DisplayKind kind;
  final String title;
  final TaskItem? task;
  final LongTermGoal? goal;
  final PlanRecord? record;
  final Granularity? scale;
  final String? period;

  String? get taskId => task?.id ?? record?.taskId;
}

class TreeProjection {
  TreeProjection(Iterable<TreeDisplayNode> roots)
    : roots = List.unmodifiable(roots) {
    for (final root in this.roots) {
      _visit(root, null);
    }
  }

  final List<TreeDisplayNode> roots;
  final Map<String, TreeDisplayNode> _index = {};
  final Map<String, String> _parent = {};
  Iterable<TreeDisplayNode> get nodes => _index.values;
  TreeDisplayNode? operator [](String? id) => _index[id];

  void _visit(TreeDisplayNode node, String? parent) {
    if (_index.containsKey(node.nodeId)) {
      throw StateError('Duplicate tree occurrence: ${node.nodeId}');
    }
    _index[node.nodeId] = node;
    if (parent != null) _parent[node.nodeId] = parent;
    for (final child in node.children) {
      _visit(child, node.nodeId);
    }
  }

  Iterable<String> ancestors(String? id) sync* {
    while (_parent[id] != null) {
      final next = _parent[id]!;
      yield next;
      id = next;
    }
  }

  List<({TreeDisplayNode node, int depth})> rows(Set<String> folded) {
    final result = <({TreeDisplayNode node, int depth})>[];
    void visit(TreeDisplayNode node, int depth) {
      result.add((node: node, depth: depth));
      if (folded.contains(node.nodeId)) return;
      for (final child in node.children) {
        visit(child, depth + 1);
      }
    }

    for (final root in roots) {
      visit(root, 0);
    }
    return result;
  }
}
