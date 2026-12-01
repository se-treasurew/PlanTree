import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import 'task_context_menu.dart';
import 'task_drag_data.dart';
import 'task_tile_parts.dart';
import 'threshold_draggable.dart';

/// Width-agnostic Linear task row reusable across desktop panes and future
/// Android V2.0 screens. Right-clicking opens the full context menu cleanly
/// without visual three-dot menu clutter.
class TaskTile extends StatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    this.parentTask,
    this.isOverdue = false,
    this.draggable = false,
    required this.onToggleDone,
    required this.onEdit,
    required this.onDeferNext,
    required this.onDeferPick,
    required this.onCopyNext,
    required this.onCopyPick,
    required this.onChangeStatus,
    required this.onDelete,
    this.onOpenTree,
    this.onUnschedule,
  });

  final TaskItem task;
  final TaskItem? parentTask;
  final bool isOverdue;
  final bool draggable;
  final VoidCallback onToggleDone;
  final VoidCallback onEdit;
  final VoidCallback onDeferNext;
  final VoidCallback onDeferPick;
  final VoidCallback onCopyNext;
  final VoidCallback onCopyPick;
  final ValueChanged<TaskStatus> onChangeStatus;
  final VoidCallback onDelete;
  final VoidCallback? onOpenTree;
  final VoidCallback? onUnschedule;

  @override
  State<TaskTile> createState() => _TaskTileState();
}

class _TaskTileState extends State<TaskTile> {
  bool _hovered = false;

  TaskContextMenuCallbacks _menuCallbacks() {
    return TaskContextMenuCallbacks(
      onToggleDone: widget.onToggleDone,
      onEdit: widget.onEdit,
      onOpenTree: widget.onOpenTree,
      onUnschedule: widget.onUnschedule,
      onDeferNext: widget.onDeferNext,
      onDeferPick: widget.onDeferPick,
      onCopyNext: widget.onCopyNext,
      onCopyPick: widget.onCopyPick,
      onChangeStatus: widget.onChangeStatus,
      onDelete: widget.onDelete,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = _buildTileBody(context);
    if (!widget.draggable) {
      return content;
    }

    final AppTokens tokens = context.tokens;
    return ThresholdDraggable<TaskDragData>(
      data: TaskDragData(task: widget.task, fromTimeline: false),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        type: MaterialType.transparency,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 260),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space3,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: tokens.accentPrimary,
              width: tokens.borderWidth,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.link, size: 14, color: tokens.accentPrimary),
              SizedBox(width: tokens.space2),
              Flexible(
                child: Text(
                  widget.task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: content),
      child: content,
    );
  }

  Widget _buildTileBody(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem task = widget.task;
    final bool mutedText = task.isDone || task.isCancelled;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (TapUpDetails details) {
          showTaskContextMenu(
            context: context,
            globalPosition: details.globalPosition,
            task: task,
            callbacks: _menuCallbacks(),
          );
        },
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space3,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: _hovered ? tokens.bgHover : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: _hovered ? tokens.borderSubtle : tokens.bgSurface,
              width: tokens.borderWidth,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: TaskStatusCheckbox(
                  key: ValueKey<String>('task_check_${task.id}'),
                  status: task.status,
                  onTap: widget.onToggleDone,
                ),
              ),
              SizedBox(width: tokens.space3),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onEdit,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        task.title,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: mutedText
                              ? tokens.textMuted
                              : (widget.isOverdue
                                  ? tokens.semanticOverdue
                                  : tokens.textPrimary),
                          decoration: mutedText
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                          decorationColor: tokens.textMuted,
                        ),
                      ),
                      if (task.note != null &&
                          task.note!.trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          task.note!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                      TaskMetaBadges(task: task, parentTask: widget.parentTask),
                    ],
                  ),
                ),
              ),
              if (widget.onOpenTree != null) ...<Widget>[
                SizedBox(width: tokens.space1),
                Tooltip(
                  message: '查看关联树',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      key: ValueKey<String>('task_tree_${task.id}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onOpenTree,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.account_tree_outlined,
                          size: 14,
                          color: _hovered
                              ? tokens.accentPrimary
                              : tokens.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
