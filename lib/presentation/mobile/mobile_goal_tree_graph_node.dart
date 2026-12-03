import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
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

/// Compact Linear mobile tree node card matching desktop's 2-row visual rhythm
/// while keeping a genuine 48px checkbox hit target and readable title width.
class MobileGoalTreeGraphNode extends ConsumerWidget {
  const MobileGoalTreeGraphNode({
    super.key,
    required this.layout,
    required this.today,
    required this.focused,
    required this.onChooseParent,
    required this.onAddChild,
    required this.onDragStart,
    required this.onDragMove,
    required this.onDragEnd,
    this.onToggleCollapse,
    this.isDragSource = false,
    this.isDragEligible = false,
    this.isDragHovered = false,
    this.isDragDimmed = false,
  });

  final TreeGraphNodeLayout layout;
  final DateTime today;
  final bool focused;
  final VoidCallback onChooseParent;
  final VoidCallback? onAddChild;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDragMove;
  final ValueChanged<Offset> onDragEnd;
  final VoidCallback? onToggleCollapse;
  final bool isDragSource;
  final bool isDragEligible;
  final bool isDragHovered;
  final bool isDragDimmed;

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
      onAddChild: onAddChild,
    );

    final Color bgColor = isDragHovered
        ? tokens.bgSelected
        : (layout.isCollapsed || focused ? tokens.bgSelected : tokens.bgSurface);
    final Color borderColor = isDragHovered
        ? tokens.accentPrimary
        : isDragEligible
        ? tokens.accentPrimary.withValues(alpha: 0.6)
        : (focused || layout.isCollapsed
              ? tokens.accentPrimary
              : tokens.borderSubtle);
    final double borderWidth = isDragHovered
        ? tokens.borderWidth * 2
        : tokens.borderWidth;

    final Widget card = Semantics(
      selected: focused,
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(color: borderColor, width: borderWidth),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 5, 6, 0),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      child: Row(
                        spacing: 4,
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
                              label: '已隐藏',
                              background: tokens.bgCanvas,
                              foreground: tokens.textMuted,
                              bordered: true,
                            ),
                          if (task.deferCount > 0)
                            TreeGraphBadge(
                              label: '延${task.deferCount}',
                              background: tokens.semanticOverdueBg,
                              foreground: tokens.semanticOverdue,
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (layout.hasChildren) ...<Widget>[
                    const SizedBox(width: 4),
                    _CollapsePill(
                      key: ValueKey<String>('mobile_tree_toggle_${task.id}'),
                      collapsed: layout.isCollapsed,
                      hiddenCount: layout.hiddenDescendantCount,
                      onTap: onToggleCollapse,
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: Row(
                children: <Widget>[
                  TaskStatusCheckbox(
                    key: ValueKey<String>('mobile_tree_status_${task.id}'),
                    status: task.status,
                    expandTouchTarget: true,
                    onTap: task.isCancelled
                        ? null
                        : () => workflow.runAction(
                            () =>
                                ref.read(taskActionsProvider).toggleDone(task),
                          ),
                  ),
                  Expanded(
                    child: _MobileTreeTitleTarget(
                      key: ValueKey<String>('mobile_tree_edit_${task.id}'),
                      onTap: openActions,
                      onLongPressMenu: movable ? null : openActions,
                      onDragStart: onDragStart,
                      onDragMove: onDragMove,
                      onDragEnd: onDragEnd,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 2, 10, 4),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            task.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontSize: 13,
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
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Opacity(
      opacity: isDragSource ? 0.35 : (isDragDimmed ? 0.42 : 1.0),
      child: card,
    );
  }
}
