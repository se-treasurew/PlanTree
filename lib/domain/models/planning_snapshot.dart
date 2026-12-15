import 'granularity.dart';
import 'layout_tree_node.dart';
import 'long_term_goal.dart';
import 'plan_event.dart';
import 'task_item.dart';

export 'long_term_goal.dart';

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
    this.action = 'defer',
    this.schedule,
  });

  final String id;
  final String taskId;
  final String title;
  final String origin;
  final String destination;
  final bool wasOverdue;
  final List<String> path;
  final String action;
  final PlanSchedule? schedule;

  String get description => switch (action) {
    'defer' => wasOverdue ? '曾逾期 · 已顺延' : '提前顺延',
    'undo' => wasOverdue ? '曾逾期 · 已撤销' : '已撤销',
    _ => wasOverdue ? '曾逾期 · 已改期' : '已改期',
  };
}

/// Immutable inputs to both projections. No connection to a writable store.
class PlanningSnapshot {
  PlanningSnapshot({
    required Iterable<TaskItem> tasks,
    required this.today,
    this.readOnly = true,
    this.isLocal = false,
    this.canRestore = false,
    Iterable<LongTermGoal> goals = const [],
    Iterable<PlanRecord> history = const [],
    Iterable<PlanEvent> events = const [],
  }) : tasks = Map.unmodifiable({
         for (final task in tasks)
           if (!task.isDeleted) task.id: task,
       }),
       goals = Map.unmodifiable({
         for (final goal in goals)
           if (!goal.isDeleted) goal.id: goal,
       }),
       history = List.unmodifiable(history),
       events = List.unmodifiable(events);

  final DateTime today;
  final bool readOnly;
  final bool isLocal;
  final bool canRestore;
  bool get isTrial => !isLocal && !readOnly;
  final Map<String, TaskItem> tasks;
  final Map<String, LongTermGoal> goals;
  final List<PlanRecord> history;
  final List<PlanEvent> events;

  late final Map<String, List<PlanRecord>> _historyByTask = _indexHistory();

  Map<String, List<PlanRecord>> _indexHistory() {
    final index = <String, List<PlanRecord>>{};
    for (final record in history) {
      (index[record.taskId] ??= []).add(record);
    }
    return index.map((id, records) => MapEntry(id, List.unmodifiable(records)));
  }

  late final Map<String, List<PlanEvent>> _eventIndex = _indexEvents();

  Map<String, List<PlanEvent>> _indexEvents() {
    final index = <String, List<PlanEvent>>{};
    for (final e in events) {
      (index[e.taskId] ??= []).add(e);
    }
    return index.map((key, value) => MapEntry(key, List.unmodifiable(value)));
  }

  List<PlanEvent> eventsFor(String taskId) => _eventIndex[taskId] ?? const [];

  List<PlanRecord> recordsFor(String taskId) =>
      _historyByTask[taskId] ?? const [];

  // Count via real relationships, including pending work in a separately
  // folded archive. Never infer this count from visible time buckets.
  late final Map<String, int> _pending = _indexPending();
  Map<String, int> _indexPending() {
    final result = <String, int>{};
    void add(String key) => result[key] = (result[key] ?? 0) + 1;
    for (final task in tasks.values) {
      if (!task.isTodo) continue;
      var current = task;
      while (current.parentId != null) {
        final parent = tasks[current.parentId];
        if (parent == null ||
            !parent.granularity.canBeParentOf(current.granularity)) {
          break;
        }
        add('task:${parent.id}');
        current = parent;
      }
      if (current.goalId != null) add('goal:${current.goalId}');
    }
    return result;
  }

  int pendingBelow(String nodeId) => _pending[nodeId] ?? 0;

  /// Only the owner carries an archive flag. Moving a branch immediately
  /// changes the inherited state, without invalidating descendants' revisions.
  String? archiveSource(TaskItem task) {
    TaskItem current = task;
    while (true) {
      if (current.isArchived) return current.title;
      final parent = tasks[current.parentId];
      if (parent == null ||
          !parent.granularity.canBeParentOf(current.granularity)) {
        break;
      }
      current = parent;
    }
    final goal = goals[current.goalId];
    return goal != null && goal.isArchived ? goal.title : null;
  }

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
    final goal = goals[current.goalId];
    if (goal != null) path.add(goal.title);
    return List.unmodifiable(path.reversed);
  }
}

enum TreePerspective { goal, time }

enum DisplayKind { goal, independent, archive, period, task, history }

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
    this.archivedBy,
    this.previous,
    this.pendingBelow = 0,
    Iterable<TreeDisplayNode> children = const [],
  }) : children = List.unmodifiable(children);

  factory TreeDisplayNode.current(
    TaskItem task, [
    Iterable<TreeDisplayNode> children = const [],
    PlanningSnapshot? source,
  ]) => TreeDisplayNode(
    nodeId: 'task:${task.id}',
    kind: DisplayKind.task,
    title: task.title,
    task: task,
    archivedBy: source?.archiveSource(task),
    pendingBelow: source?.pendingBelow('task:${task.id}') ?? 0,
    previous: source?.recordsFor(task.id).lastOrNull,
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
  final String? archivedBy;
  final PlanRecord? previous;
  final int pendingBelow;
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
