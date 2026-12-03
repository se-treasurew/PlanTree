import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../views/tree_review/tree_graph_parts.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_tile_parts.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_task_actions.dart';

/// Lightweight touch tree node sharing the desktop visual language without
/// nested cards: period badge, state checkbox, and title status semantics.
class MobileGoalTreeNodeRow extends ConsumerWidget {
  const MobileGoalTreeNodeRow({
    super.key,
    required this.node,
    required this.anchorDate,
    required this.today,
    required this.isCollapsed,
    required this.hiddenDescendantCount,
    this.onToggleCollapse,
    this.onChooseParent,
  });

  final TaskTreeNode node;
  final DateTime anchorDate;
  final DateTime today;
  final bool isCollapsed;
  final int hiddenDescendantCount;
  final VoidCallback? onToggleCollapse;
  final ValueChanged<TaskItem>? onChooseParent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TaskItem task = node.task;
    final bool hidden = node.isViewHidden;
    final bool muted = hidden || task.isDone || task.isCancelled;
    final ValueChanged<TaskItem>? chooseParent = onChooseParent;
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: anchorDate,
      today: today,
      fullScreenEditor: true,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: tokens.touchTargetMin,
          height: tokens.touchTargetMin,
          child: onToggleCollapse == null
              ? null
              : IconButton(
                  key: ValueKey<String>('mobile_tree_toggle_${task.id}'),
                  tooltip: isCollapsed ? '展开子任务' : '折叠子任务',
                  color: tokens.textSecondary,
                  onPressed: onToggleCollapse,
                  icon: Icon(
                    isCollapsed ? Icons.chevron_right : Icons.expand_more,
                    size: 20,
                  ),
                ),
        ),
        SizedBox(
          width: tokens.touchTargetMin,
          height: tokens.touchTargetMin,
          child: Center(
            child: TaskStatusCheckbox(
              key: ValueKey<String>('mobile_tree_status_${task.id}'),
              status: task.status,
              onTap: task.isCancelled
                  ? null
                  : () => workflow.runAction(
                      () => ref.read(taskActionsProvider).toggleDone(task),
                    ),
            ),
          ),
        ),
        Expanded(
          child: InkWell(
            key: ValueKey<String>('mobile_tree_edit_${task.id}'),
            onTap: () => workflow.openEditDialog(task),
            onLongPress: () => showMobileTaskActions(
              context: context,
              task: task,
              workflow: workflow,
              onReparent: chooseParent == null
                  ? null
                  : () => chooseParent(task),
            ),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.space2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Wrap(
                    spacing: tokens.space1,
                    runSpacing: tokens.space1,
                    children: <Widget>[
                      TreeGraphBadge(
                        label: PeriodFormatters.formatPeriodBadge(
                          task.granularity,
                          task.periodKey,
                        ),
                        background: hidden
                            ? tokens.bgCanvas
                            : tokens.bgSelected,
                        foreground: hidden
                            ? tokens.textMuted
                            : tokens.accentPrimary,
                      ),
                      if (hidden)
                        TreeGraphBadge(
                          label: '视图已隐藏',
                          background: tokens.bgCanvas,
                          foreground: tokens.textMuted,
                          bordered: true,
                        ),
                      if (task.deferCount > 0)
                        TreeGraphBadge(
                          label: '顺延 ${task.deferCount} 次',
                          background: tokens.semanticOverdueBg,
                          foreground: tokens.semanticOverdue,
                        ),
                      if (isCollapsed && hiddenDescendantCount > 0)
                        TreeGraphBadge(
                          label: '+$hiddenDescendantCount 子任务',
                          background: tokens.bgSelected,
                          foreground: tokens.accentPrimary,
                        ),
                    ],
                  ),
                  SizedBox(height: tokens.space1),
                  Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: muted ? tokens.textMuted : tokens.textPrimary,
                      decoration: (task.isDone || task.isCancelled)
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          width: tokens.touchTargetMin,
          height: tokens.touchTargetMin,
          child: IconButton(
            key: ValueKey<String>('mobile_tree_menu_${task.id}'),
            tooltip: '更多任务操作',
            color: tokens.textSecondary,
            onPressed: () => showMobileTaskActions(
              context: context,
              task: task,
              workflow: workflow,
              onReparent: chooseParent == null
                  ? null
                  : () => chooseParent(task),
            ),
            icon: const Icon(Icons.more_horiz, size: 20),
          ),
        ),
      ],
    );
  }
}
