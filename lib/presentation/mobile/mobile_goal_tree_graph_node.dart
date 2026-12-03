import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import '../providers/day_view_providers.dart';
import '../views/tree_review/tree_graph_parts.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_tile_parts.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_task_actions.dart';

class MobileGoalTreeGraphNode extends ConsumerWidget {
  const MobileGoalTreeGraphNode({
    super.key,
    required this.layout,
    required this.today,
    this.onToggleCollapse,
  });

  final TreeGraphNodeLayout layout;
  final DateTime today;
  final VoidCallback? onToggleCollapse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TaskItem task = layout.node.task;
    final bool hidden = layout.node.isViewHidden;
    final bool muted = hidden || task.isDone || task.isCancelled;
    final DateTime anchor =
        task.granularity.tryParsePeriodRange(task.periodKey)?.start ?? today;
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: anchor,
      today: today,
      fullScreenEditor: true,
    );

    return Container(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: layout.isCollapsed
              ? tokens.accentPrimary
              : tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Row(
              children: <Widget>[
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
                              () => ref
                                  .read(taskActionsProvider)
                                  .toggleDone(task),
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    key: ValueKey<String>('mobile_tree_edit_${task.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => workflow.openEditDialog(task),
                    onLongPress: () => showMobileTaskActions(
                      context: context,
                      task: task,
                      workflow: workflow,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: tokens.space2),
                      child: Center(
                        child: Text(
                          task.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w500,
                                color: muted
                                    ? tokens.textMuted
                                    : tokens.textPrimary,
                                decoration: (task.isDone || task.isCancelled)
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationColor: tokens.textMuted,
                              ),
                        ),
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
                    ),
                    icon: const Icon(Icons.more_horiz, size: 20),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 56,
            child: Row(
              children: <Widget>[
                SizedBox(width: tokens.space2),
                Expanded(
                  child: Wrap(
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
                      if (layout.isCollapsed &&
                          layout.hiddenDescendantCount > 0)
                        TreeGraphBadge(
                          label: '+${layout.hiddenDescendantCount} 子任务',
                          background: tokens.bgSelected,
                          foreground: tokens.accentPrimary,
                        ),
                    ],
                  ),
                ),
                if (layout.hasChildren)
                  SizedBox(
                    width: tokens.touchTargetMin,
                    height: tokens.touchTargetMin,
                    child: IconButton(
                      key: ValueKey<String>('mobile_tree_toggle_${task.id}'),
                      tooltip: layout.isCollapsed ? '展开子任务' : '折叠子任务',
                      color: tokens.textSecondary,
                      onPressed: onToggleCollapse,
                      icon: Icon(
                        layout.isCollapsed
                            ? Icons.chevron_right
                            : Icons.expand_more,
                        size: 20,
                      ),
                    ),
                  )
                else
                  SizedBox(width: tokens.space2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
