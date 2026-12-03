import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../widgets/linear_surface_button.dart';
import 'mobile_goal_tree_branch.dart';

Granularity childGranularityFor(Granularity parent) => switch (parent) {
  Granularity.year => Granularity.month,
  Granularity.month => Granularity.week,
  Granularity.week || Granularity.day => Granularity.day,
};

({int total, List<String> parentIds}) summarizeMobileForest(
  List<TaskTreeNode> forest,
) {
  int total = 0;
  final List<String> parentIds = <String>[];
  void walk(List<TaskTreeNode> nodes) {
    for (final TaskTreeNode node in nodes) {
      total++;
      if (node.children.isNotEmpty) {
        parentIds.add(node.task.id);
        walk(node.children);
      }
    }
  }

  walk(forest);
  return (total: total, parentIds: parentIds);
}

List<String>? ancestorIdsInForest(List<TaskTreeNode> forest, String taskId) {
  final Map<String, String?> parents = <String, String?>{};
  void collect(TaskTreeNode node, String? parentId) {
    parents[node.task.id] = parentId;
    for (final TaskTreeNode child in node.children) {
      collect(child, node.task.id);
    }
  }

  for (final TaskTreeNode root in forest) {
    collect(root, null);
  }
  if (!parents.containsKey(taskId)) return null;
  final List<String> ancestors = <String>[];
  String? current = parents[taskId];
  while (current != null) {
    ancestors.add(current);
    current = parents[current];
  }
  return ancestors;
}

/// Card-grouped mobile tree list with floating search and expand/collapse pill.
class MobileGoalTreeList extends StatelessWidget {
  const MobileGoalTreeList({
    super.key,
    required this.forest,
    required this.today,
    required this.focusedTaskId,
    required this.collapsedIds,
    required this.hasParents,
    required this.onToggleCollapse,
    required this.onChooseParent,
    required this.onAddChild,
    required this.onLocate,
    required this.onExpandAll,
    required this.onCollapseAll,
  });

  final List<TaskTreeNode> forest;
  final DateTime today;
  final String? focusedTaskId;
  final Set<String> collapsedIds;
  final bool hasParents;
  final ValueChanged<String> onToggleCollapse;
  final ValueChanged<TaskItem> onChooseParent;
  final ValueChanged<TaskItem> onAddChild;
  final VoidCallback onLocate;
  final VoidCallback onExpandAll;
  final VoidCallback onCollapseAll;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ListView.separated(
          key: const ValueKey<String>('mobile_tree_list'),
          padding: EdgeInsets.fromLTRB(
            tokens.space3,
            tokens.space3,
            tokens.space3,
            72,
          ),
          itemCount: forest.length,
          separatorBuilder: (BuildContext _, int _) =>
              SizedBox(height: tokens.space2),
          itemBuilder: (BuildContext context, int index) => DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                color: tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.space1),
              child: MobileGoalTreeBranch(
                key: ValueKey<String>(forest[index].task.id),
                node: forest[index],
                today: today,
                initiallyExpanded: true,
                focusedTaskId: focusedTaskId,
                collapsedNodeIds: collapsedIds,
                onToggleCollapse: onToggleCollapse,
                onChooseParent: onChooseParent,
                onAddChild: onAddChild,
              ),
            ),
          ),
        ),
        Positioned(
          right: 10,
          bottom: 10,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                color: tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 2,
                children: <Widget>[
                  LinearSurfaceButton(
                    key: const ValueKey<String>('mobile_tree_locate'),
                    icon: Icons.search_rounded,
                    tooltip: '定位任务',
                    compact: true,
                    touchTarget: true,
                    onTap: onLocate,
                  ),
                  if (collapsedIds.isNotEmpty)
                    LinearSurfaceButton(
                      key: const ValueKey<String>('mobile_tree_expand_all'),
                      icon: Icons.unfold_more,
                      tooltip: '展开全部',
                      compact: true,
                      touchTarget: true,
                      onTap: onExpandAll,
                    )
                  else
                    LinearSurfaceButton(
                      key: const ValueKey<String>('mobile_tree_collapse_all'),
                      icon: Icons.unfold_less,
                      tooltip: '全部折叠',
                      compact: true,
                      touchTarget: true,
                      onTap: hasParents ? onCollapseAll : null,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
