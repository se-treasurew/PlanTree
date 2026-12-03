import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import '../providers/day_view_providers.dart';
import '../views/tree_review/tree_graph_parts.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_tile_parts.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_task_actions.dart';

part 'mobile_goal_tree_title_target.dart';

class MobileGoalTreeGraphNode extends ConsumerWidget {
  const MobileGoalTreeGraphNode({
    super.key,
    required this.layout,
    required this.today,
    required this.focused,
    required this.onChooseParent,
    required this.onDragStart,
    required this.onDragMove,
    required this.onDragEnd,
    this.onToggleCollapse,
  });

  final TreeGraphNodeLayout layout;
  final DateTime today;
  final bool focused;
  final VoidCallback onChooseParent;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDragMove;
  final ValueChanged<Offset> onDragEnd;
  final VoidCallback? onToggleCollapse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TaskItem task = layout.node.task;
    final bool movable = task.granularity != Granularity.year;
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
    void openActions() => showMobileTaskActions(
      context: context,
      task: task,
      workflow: workflow,
      onReparent: movable ? onChooseParent : null,
    );

    return Semantics(
      selected: focused,
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: focused || layout.isCollapsed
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
                    child: _MobileTreeTitleTarget(
                      key: ValueKey<String>('mobile_tree_edit_${task.id}'),
                      onTap: () => workflow.openEditDialog(task),
                      onLongPressMenu: movable ? null : openActions,
                      onDragStart: onDragStart,
                      onDragMove: onDragMove,
                      onDragEnd: onDragEnd,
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
                      onPressed: openActions,
                      icon: const Icon(Icons.more_horiz, size: 20),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.only(bottom: tokens.space2),
              child: Row(
                children: <Widget>[
                  SizedBox(width: tokens.space2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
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
                        if (hidden || layout.isCollapsed)
                          Text(
                            <String>[
                              if (hidden) '视图已隐藏',
                              if (layout.isCollapsed)
                                '+${layout.hiddenDescendantCount} 子任务',
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: tokens.textSecondary),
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
      ),
    );
  }
}
