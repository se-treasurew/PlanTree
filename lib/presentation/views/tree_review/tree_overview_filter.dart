import '../../../domain/models/task_tree_node.dart';
import '../../providers/workspace_providers.dart';

/// Shared tree-overview filtering so desktop and mobile never diverge.
List<TaskTreeNode> applyTreeOverviewFilter(
  List<TaskTreeNode> forest,
  TreeOverviewFilter filter,
) => switch (filter) {
  TreeOverviewFilter.all => forest,
  TreeOverviewFilter.linkedOnly => forest
      .where((TaskTreeNode node) => node.children.isNotEmpty)
      .toList(),
  TreeOverviewFilter.todoOnly => forest
      .map(pruneNonTodoTreeNode)
      .whereType<TaskTreeNode>()
      .toList(),
};

/// Keeps todo nodes plus ancestors required to preserve their hierarchy.
TaskTreeNode? pruneNonTodoTreeNode(TaskTreeNode node) {
  final List<TaskTreeNode> kept = node.children
      .map(pruneNonTodoTreeNode)
      .whereType<TaskTreeNode>()
      .toList();
  if (!node.task.isTodo && kept.isEmpty) return null;
  return TaskTreeNode(
    task: node.task,
    isViewHidden: node.isViewHidden,
    children: kept,
  );
}

int countTreeNodes(List<TaskTreeNode> nodes) => nodes.fold(
  0,
  (int sum, TaskTreeNode node) => sum + 1 + countTreeNodes(node.children),
);

int countTreeDescendants(TaskTreeNode node) => countTreeNodes(node.children);
