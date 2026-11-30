import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_tree_node.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/reparent_task_dialog.dart';
import '../../widgets/task_workflow_helper.dart';
import '../../widgets/tree_node_row.dart';

/// Full-workspace attribution tree overview showing all live tasks organized as
/// a strict partial-order forest, preserving hidden-view intermediate nodes and
/// supporting reparenting without progress roll-up bars.
class TreeReviewView extends ConsumerWidget {
  const TreeReviewView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
    final TreeOverviewFilter filter = ref.watch(treeOverviewFilterProvider);
    final List<TaskTreeNode> rawForest = ref.watch(taskForestProvider);
    final List<TaskTreeNode> forest = _applyFilter(rawForest, filter);
    final int totalVisibleNodes = _countNodes(forest);

    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: selectedDate,
      today: today,
    );

    Future<void> handleReparent(TaskItem task) async {
      final List<TaskItem> allLive =
          ref.read(allLiveTasksProvider).value ?? const <TaskItem>[];
      final ReparentChoice? choice = await showReparentTaskDialog(
        context,
        task: task,
        allLiveTasks: allLive,
      );
      if (choice == null) {
        return;
      }
      await workflow.runAction(
        () => actions.reparentTask(task.id, choice.parentId),
        successMessage: choice.parentId == null ? '已设为独立根节点' : '已更新父任务挂载',
      );
    }

    List<Widget> buildSubtreeRows(TaskTreeNode node, int depth) {
      final List<Widget> widgets = <Widget>[
        TreeNodeRow(
          key: ValueKey<String>('overview_node_${node.task.id}'),
          node: node,
          depth: depth,
          onToggleDone: () =>
              workflow.runAction(() => actions.toggleDone(node.task)),
          onEdit: () => workflow.openEditDialog(node.task),
          onReparent: () => handleReparent(node.task),
          onDelete: () => workflow.handleSafeDelete(node.task),
        ),
      ];
      for (final TaskTreeNode child in node.children) {
        widgets.addAll(buildSubtreeRows(child, depth + 1));
      }
      return widgets;
    }

    return ColoredBox(
      color: tokens.bgSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 52,
            padding: EdgeInsets.symmetric(horizontal: tokens.space4),
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              border: Border(
                bottom: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                Text(
                  '目标树总览',
                  key: const ValueKey<String>('workspace_title'),
                  style: textTheme.titleLarge,
                ),
                SizedBox(width: tokens.space2),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space2,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.bgCanvas,
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    border: Border.all(
                      color: tokens.borderSubtle,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Text(
                    '$totalVisibleNodes 个节点',
                    style: AppTheme.tabular(textTheme.labelSmall!),
                  ),
                ),
                SizedBox(width: tokens.space4),
                for (final TreeOverviewFilter option
                    in TreeOverviewFilter.values) ...<Widget>[
                  LinearSurfaceButton(
                    key: ValueKey<String>('tree_filter_${option.name}'),
                    label: option.label,
                    compact: true,
                    isActive: filter == option,
                    onTap: () => ref
                        .read(treeOverviewFilterProvider.notifier)
                        .select(option),
                  ),
                  SizedBox(width: tokens.space1),
                ],
                const Spacer(),
                LinearSurfaceButton(
                  key: const ValueKey<String>('create_task_button'),
                  icon: Icons.add,
                  label: '新建任务',
                  isPrimary: true,
                  onTap: () => workflow.openCreateDialog(
                    initialGranularity: Granularity.year,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: forest.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.account_tree_outlined,
                          size: 28,
                          color: tokens.textMuted,
                        ),
                        SizedBox(height: tokens.space2),
                        Text(
                          '暂无符合条件的任务节点',
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                        SizedBox(height: tokens.space1),
                        Text(
                          '跨级关联（如 日 → 月 → 年）将在此呈现，用于目标归因与复盘',
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.all(tokens.space4),
                    itemCount: forest.length,
                    separatorBuilder: (BuildContext _, int _) =>
                        SizedBox(height: tokens.space3),
                    itemBuilder: (BuildContext _, int index) {
                      final TaskTreeNode root = forest[index];
                      return Container(
                        padding: EdgeInsets.all(tokens.space3),
                        decoration: BoxDecoration(
                          color: tokens.bgCanvas,
                          borderRadius: BorderRadius.circular(tokens.radiusMd),
                          border: Border.all(
                            color: tokens.borderSubtle,
                            width: tokens.borderWidth,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: buildSubtreeRows(root, 0),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  static List<TaskTreeNode> _applyFilter(
    List<TaskTreeNode> forest,
    TreeOverviewFilter filter,
  ) {
    return switch (filter) {
      TreeOverviewFilter.all => forest,
      TreeOverviewFilter.linkedOnly =>
        forest.where((TaskTreeNode n) => n.children.isNotEmpty).toList(),
      TreeOverviewFilter.todoOnly => forest
          .map(_pruneNonTodo)
          .whereType<TaskTreeNode>()
          .toList(),
    };
  }

  static TaskTreeNode? _pruneNonTodo(TaskTreeNode node) {
    final List<TaskTreeNode> keptChildren = node.children
        .map(_pruneNonTodo)
        .whereType<TaskTreeNode>()
        .toList();
    if (!node.task.isTodo && keptChildren.isEmpty) {
      return null;
    }
    return TaskTreeNode(
      task: node.task,
      isViewHidden: node.isViewHidden,
      children: keptChildren,
    );
  }

  static int _countNodes(List<TaskTreeNode> nodes) {
    int count = 0;
    for (final TaskTreeNode node in nodes) {
      count += 1 + _countNodes(node.children);
    }
    return count;
  }
}
