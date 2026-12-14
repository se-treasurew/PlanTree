import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/linear_action_target.dart';
import '../../widgets/task_color_mark.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_drag_data.dart';
import '../../widgets/task_period_markers.dart';
import '../../widgets/task_tile_parts.dart';

/// Upper-level task row inside Day View's left reference bar that accepts
/// dragged Day tasks to establish a `parent_id` link and opens a context menu
/// on right-click.
class UpperTaskDropRow extends StatefulWidget {
  const UpperTaskDropRow({
    super.key,
    required this.task,
    required this.onTap,
    required this.onToggleDone,
    required this.onDelete,
    required this.onAttachChild,
    this.onOpenTree,
    this.menuCallbacks,
  });

  final TaskItem task;
  final VoidCallback onTap;
  final VoidCallback onToggleDone;
  final VoidCallback onDelete;
  final ValueChanged<TaskItem> onAttachChild;
  final VoidCallback? onOpenTree;
  final TaskContextMenuCallbacks? menuCallbacks;

  @override
  State<UpperTaskDropRow> createState() => _UpperTaskDropRowState();
}

class _UpperTaskDropRowState extends State<UpperTaskDropRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem task = widget.task;

    return DragTarget<TaskDragData>(
      key: ValueKey<String>('upper_drop_target_${task.id}'),
      onWillAcceptWithDetails: (DragTargetDetails<TaskDragData> details) {
        final TaskItem incoming = details.data.task;
        return task.granularity.canBeParentOf(incoming.granularity) &&
            incoming.parentId != task.id;
      },
      onAcceptWithDetails: (DragTargetDetails<TaskDragData> details) {
        widget.onAttachChild(details.data.task);
      },
      builder:
          (
            BuildContext context,
            List<TaskDragData?> candidateData,
            List<dynamic> rejectedData,
          ) {
            final bool isDropActive = candidateData.isNotEmpty;
            final Color bg = isDropActive
                ? tokens.bgSelected
                : (_hovered ? tokens.bgHover : tokens.bgSurface);
            final Color borderColor = isDropActive
                ? tokens.accentPrimary
                : tokens.borderSubtle;

            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onSecondaryTapUp: (TapUpDetails details) {
                  showTaskContextMenu(
                    context: context,
                    globalPosition: details.globalPosition,
                    task: task,
                    callbacks:
                        widget.menuCallbacks ??
                        TaskContextMenuCallbacks(
                          onToggleDone: widget.onToggleDone,
                          onEdit: widget.onTap,
                          onOpenTree: widget.onOpenTree,
                          onDelete: widget.onDelete,
                        ),
                  );
                },
                child: AnimatedContainer(
                  duration: tokens.hoverDuration,
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space2,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    border: Border.all(
                      color: borderColor,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      TaskStatusCheckbox(
                        status: task.status,
                        focusLabel: task.title,
                        onTap: widget.onToggleDone,
                      ),
                      SizedBox(width: tokens.space2),
                      Expanded(
                        child: LinearActionTarget(
                          onTap: widget.onTap,
                          child: TaskColorText(
                            task.title,
                            color: task.color,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: task.isDone || task.isCancelled
                                  ? tokens.textMuted
                                  : tokens.textPrimary,
                              decoration: task.isDone || task.isCancelled
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                      TaskPeriodMarkers(task: task, iconsOnly: true),
                      if (widget.onOpenTree != null)
                        LinearActionTarget(
                          key: ValueKey<String>('upper_tree_${task.id}'),
                          onTap: widget.onOpenTree,
                          child: Tooltip(
                            message: '查看关联树',
                            child: Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.account_tree_outlined,
                                size: 13,
                                color: _hovered
                                    ? tokens.accentPrimary
                                    : tokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                      if (_hovered || isDropActive)
                        GestureDetector(
                          key: ValueKey<String>('delete_upper_${task.id}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onDelete,
                          child: Tooltip(
                            message: '删除任务',
                            child: Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.delete_outline,
                                size: 14,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
    );
  }
}
