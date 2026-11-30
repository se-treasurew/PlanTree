import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/workspace_providers.dart';
import 'linear_surface_button.dart';
import 'reparent_task_dialog.dart';
import 'task_workflow_helper.dart';
import 'tree_node_row.dart';

/// Right-side 380px attribution tree drawer (1px left border, zero shadow).
class RelationTreeDrawer extends ConsumerWidget {
  const RelationTreeDrawer({super.key});

  static const double drawerWidth = 380.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
      if (choice == null) {
        return;
      }
      await workflow.runAction(
        () => actions.reparentTask(task.id, choice.parentId),
        successMessage: choice.parentId == null ? '已设为独立根节点' : '已更新父任务挂载',
      );
    }

    final List<Widget> rows = <Widget>[];
    void collectRows(TaskTreeNode node, int depth) {
      rows.add(
        TreeNodeRow(
          key: ValueKey<String>('drawer_node_${node.task.id}'),
          node: node,
          depth: depth,
          isFocused: node.task.id == tree.focusTaskId,
          onToggleDone: () =>
              workflow.runAction(() => actions.toggleDone(node.task)),
          onEdit: () => workflow.openEditDialog(node.task),
          onReparent: () => handleReparent(node.task),
          onDelete: () => workflow.handleSafeDelete(node.task),
        ),
      );
      for (final TaskTreeNode child in node.children) {
        collectRows(child, depth + 1);
      }
    }

    collectRows(tree.rootNode, 0);

    return Container(
      key: const ValueKey<String>('relation_tree_drawer'),
      width: drawerWidth,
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
