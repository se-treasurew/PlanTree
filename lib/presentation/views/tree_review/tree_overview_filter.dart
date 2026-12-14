import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/task_tree_node.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/workspace_providers.dart';

typedef TreeFilterResult = ({List<TaskTreeNode> nodes, int? matchCount});

final filteredTaskForestProvider = Provider.autoDispose<TreeFilterResult>(
  (ref) => applyTreeOverviewFilter(
    ref.watch(taskForestProvider),
    ref.watch(treeOverviewFilterProvider),
    selectedDate: ref.watch(selectedDateProvider),
    today: ref.watch(localCalendarDayProvider),
  ),
);

/// Shared tree-overview filtering so desktop and mobile never diverge.
TreeFilterResult applyTreeOverviewFilter(
  List<TaskTreeNode> forest,
  TreeOverviewFilter filter, {
  required DateTime selectedDate,
  required DateTime today,
}) {
  if (filter == TreeOverviewFilter.all) {
    return (nodes: forest, matchCount: null);
  }
  if (filter == TreeOverviewFilter.linkedOnly) {
    return (
      nodes: forest.where((node) => node.children.isNotEmpty).toList(),
      matchCount: null,
    );
  }
  int matchCount = 0;
  const lifecycle = TaskLifecycleService();
  // Keep just the path to each match, including cross-period parents.
  TaskTreeNode? prune(TaskTreeNode node) {
    final kept = node.children.map(prune).whereType<TaskTreeNode>().toList();
    final matches = switch (filter) {
      TreeOverviewFilter.todoOnly => node.task.isTodo,
      TreeOverviewFilter.deferred => lifecycle.isDeferredInto(
        node.task,
        selectedDate,
      ),
      TreeOverviewFilter.overdue => lifecycle.isOverdue(node.task, today),
      _ => false,
    };
    if (!matches && kept.isEmpty) return null;
    if (matches) matchCount++;
    return TaskTreeNode(
      task: node.task,
      isViewHidden: node.isViewHidden,
      children: kept,
    );
  }

  final nodes = forest.map(prune).whereType<TaskTreeNode>().toList();
  return (
    nodes: nodes,
    matchCount: filter == TreeOverviewFilter.todoOnly ? null : matchCount,
  );
}

int countTreeNodes(List<TaskTreeNode> nodes) => nodes.fold(
  0,
  (int sum, TaskTreeNode node) => sum + 1 + countTreeNodes(node.children),
);

int countTreeDescendants(TaskTreeNode node) => countTreeNodes(node.children);
