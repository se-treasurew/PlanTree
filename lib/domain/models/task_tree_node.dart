import 'layout_tree_node.dart';
import 'task_item.dart';

/// Immutable node in a multi-granularity task attribution / review forest.
///
/// Never carries rolled-up child completion percentages (forbidden by V1.0 spec).
class TaskTreeNode implements LayoutTreeNode<TaskTreeNode> {
  const TaskTreeNode({
    required this.task,
    required this.children,
    required this.isViewHidden,
  });

  final TaskItem task;
  @override
  String get nodeId => task.id;
  @override
  final List<TaskTreeNode> children;
  final bool isViewHidden;

  bool get isLeaf => children.isEmpty;
}

/// Complete connected lineage for a focused task (used by the right-side
/// relation drawer): root tree + ordered ancestor IDs from root down to parent.
class TaskRelationTree {
  const TaskRelationTree({
    required this.focusTaskId,
    required this.rootNode,
    required this.ancestorIds,
  });

  final String focusTaskId;
  final TaskTreeNode rootNode;
  final List<String> ancestorIds;
}
