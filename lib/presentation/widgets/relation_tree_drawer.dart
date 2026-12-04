import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../providers/workspace_providers.dart';
import 'linear_surface_button.dart';
import 'reparent_task_dialog.dart';
import 'task_context_menu.dart';
import 'task_workflow_helper.dart';
import 'tree_node_row.dart';

/// Right-side 380px attribution tree drawer (1px left border, zero shadow)
/// supporting subtree collapse, right-click actions, and jumping to the full
/// visual Tree Overview graph.
class RelationTreeDrawer extends ConsumerStatefulWidget {
  const RelationTreeDrawer({super.key});

  static const double drawerWidth = 380.0;

  @override
  ConsumerState<RelationTreeDrawer> createState() => _RelationTreeDrawerState();
}

class _RelationTreeDrawerState extends ConsumerState<RelationTreeDrawer> {
  final Set<String> _collapsedIds = <String>{};

  void _toggleCollapse(String taskId) {
    setState(() {
      if (!_collapsedIds.remove(taskId)) {
        _collapsedIds.add(taskId);
      }
    });
  }

  int _countDescendants(TaskTreeNode node) {
    int count = 0;
    for (final TaskTreeNode child in node.children) {
      count += 1 + _countDescendants(child);
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final TaskRelationTree? tree = ref.watch(focusedRelationTreeProvider);
    if (tree == null) {
      return const SizedBox.shrink();
    }

    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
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
      if (choice == null || !context.mounted || choice.parentId == task.parentId) {
        return;
      }
      await workflow.runAction(
        () => actions.reparentTask(
          task.id,
          choice.parentId,
          expectedParentId: task.parentId,
        ),
        successMessage: choice.parentId == null ? '已设为独立根节点' : '已更新父任务挂载',
      );
    }

    final List<Widget> rows = <Widget>[];
    void collectRows(TaskTreeNode node, int depth) {
      final TaskItem task = node.task;
      final bool isCollapsed =
          node.children.isNotEmpty && _collapsedIds.contains(task.id);
      rows.add(
        TreeNodeRow(
          key: ValueKey<String>('drawer_node_${task.id}'),
          node: node,
          depth: depth,
          isFocused: task.id == tree.focusTaskId,
          isCollapsed: isCollapsed,
          hiddenDescendantCount: isCollapsed ? _countDescendants(node) : 0,
          onToggleCollapse: node.children.isEmpty
              ? null
              : () => _toggleCollapse(task.id),
          menuCallbacks: TaskContextMenuCallbacks(
            isSubtreeCollapsed: isCollapsed,
            onToggleSubtree: node.children.isEmpty
                ? null
                : () => _toggleCollapse(task.id),
            onToggleDone: () =>
                workflow.runAction(() => actions.toggleDone(task)),
            onEdit: () => workflow.openEditDialog(task),
            onReparent: () => handleReparent(task),
            onUnschedule: task.isScheduled
                ? () => workflow.runAction(
                      () => actions.unscheduleTask(task.id),
                      successMessage: '已取消排期',
                    )
                : null,
            onDeferNext: () => workflow.runAction(
              () => actions.deferTask(
                task.id,
                task.granularity.shiftPeriodKey(task.periodKey, 1),
              ),
            ),
            onDeferPick: () => workflow.handleDeferPick(task),
            onCopyNext: () => workflow.runAction(
              () => actions.copyTaskToPeriod(
                task.id,
                task.granularity.shiftPeriodKey(task.periodKey, 1),
              ),
            ),
            onCopyPick: () => workflow.handleCopyPick(task),
            onChangeStatus: (TaskStatus s) =>
                workflow.runAction(() => actions.setStatus(task.id, s)),
            onDelete: () => workflow.handleSafeDelete(task),
          ),
        ),
      );
      if (!isCollapsed) {
        for (final TaskTreeNode child in node.children) {
          collectRows(child, depth + 1);
        }
      }
    }

    collectRows(tree.rootNode, 0);

    return Container(
      key: const ValueKey<String>('relation_tree_drawer'),
      width: RelationTreeDrawer.drawerWidth,
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          left: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 52,
            padding: EdgeInsets.symmetric(horizontal: tokens.space4),
            decoration: BoxDecoration(
              color: tokens.bgCanvas,
              border: Border(
                bottom: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.account_tree_outlined,
                  size: 16,
                  color: tokens.accentPrimary,
                ),
                SizedBox(width: tokens.space2),
                Text('关联复盘树', style: textTheme.titleLarge),
                const Spacer(),
                LinearSurfaceButton(
                  key: const ValueKey<String>('drawer_open_overview'),
                  icon: Icons.open_in_full,
                  compact: true,
                  tooltip: '在目标树总览的树形图中查看',
                  onTap: () {
                    ref.read(relationDrawerTaskIdProvider.notifier).close();
                    ref
                        .read(treeOverviewModeProvider.notifier)
                        .select(TreeOverviewMode.graph);
                    ref
                        .read(shellNavigationProvider.notifier)
                        .select(AppSection.treeReview);
                  },
                ),
                SizedBox(width: tokens.space1),
                LinearSurfaceButton(
                  key: const ValueKey<String>('close_relation_drawer'),
                  icon: Icons.close,
                  compact: true,
                  tooltip: '关闭抽屉 (Esc)',
                  onTap: () =>
                      ref.read(relationDrawerTaskIdProvider.notifier).close(),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(tokens.space3),
              children: rows,
            ),
          ),
        ],
      ),
    );
  }
}
