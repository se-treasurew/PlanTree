import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import 'linear_surface_button.dart';
import 'task_color_mark.dart';
import 'task_context_menu.dart';
import 'task_tile_parts.dart';

/// Compact upper-goal strip shared by Week (`WEEK`), Month (`MONTH`), and
/// Year (`YEAR`) workspaces.
class PeriodGoalStrip extends StatelessWidget {
  const PeriodGoalStrip({
    super.key,
    required this.title,
    required this.addButtonLabel,
    required this.tasks,
    required this.onAddGoal,
    required this.onToggleDone,
    required this.onEdit,
    required this.onOpenTree,
    required this.onDelete,
    this.menuCallbacksBuilder,
  });

  final String title;
  final String addButtonLabel;
  final List<TaskItem> tasks;
  final VoidCallback onAddGoal;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem> onEdit;
  final ValueChanged<TaskItem> onOpenTree;
  final ValueChanged<TaskItem> onDelete;
  final TaskContextMenuCallbacks Function(TaskItem task)? menuCallbacksBuilder;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space4,
        vertical: tokens.space3,
      ),
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '$title (${tasks.length})',
                style: AppTheme.tabular(textTheme.titleSmall!),
              ),
              const Spacer(),
              LinearSurfaceButton(
                key: ValueKey<String>('add_goal_strip_$title'),
                icon: Icons.add,
                label: addButtonLabel,
                compact: true,
                onTap: onAddGoal,
              ),
            ],
          ),
          if (tasks.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: tokens.space2),
              child: Text(
                '暂无$title',
                style: textTheme.labelSmall?.copyWith(color: tokens.textMuted),
              ),
            )
          else
            Padding(
              padding: EdgeInsets.only(top: tokens.space2),
              child: Wrap(
                spacing: tokens.space2,
                runSpacing: tokens.space2,
                children: tasks
                    .map(
                      (TaskItem task) => _GoalChip(
                        task: task,
                        onToggleDone: () => onToggleDone(task),
                        onEdit: () => onEdit(task),
                        onOpenTree: () => onOpenTree(task),
                        onDelete: () => onDelete(task),
                        menuCallbacks: menuCallbacksBuilder?.call(task),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _GoalChip extends StatefulWidget {
  const _GoalChip({
    required this.task,
    required this.onToggleDone,
    required this.onEdit,
    required this.onOpenTree,
    required this.onDelete,
    this.menuCallbacks,
  });

  final TaskItem task;
  final VoidCallback onToggleDone;
  final VoidCallback onEdit;
  final VoidCallback onOpenTree;
  final VoidCallback onDelete;
  final TaskContextMenuCallbacks? menuCallbacks;

  @override
  State<_GoalChip> createState() => _GoalChipState();
}

class _GoalChipState extends State<_GoalChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TaskItem task = widget.task;
    final bool muted = task.isDone || task.isCancelled;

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
            callbacks: widget.menuCallbacks ??
                TaskContextMenuCallbacks(
                  onToggleDone: widget.onToggleDone,
                  onEdit: widget.onEdit,
                  onOpenTree: widget.onOpenTree,
                  onDelete: widget.onDelete,
                ),
          );
        },
        child: AnimatedContainer(
        duration: tokens.hoverDuration,
        constraints: const BoxConstraints(maxWidth: 280),
        padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 5),
        decoration: BoxDecoration(
          color: _hovered ? tokens.bgHover : tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: _hovered ? tokens.borderStrong : tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TaskStatusCheckbox(
              status: task.status,
              onTap: widget.onToggleDone,
            ),
            SizedBox(width: tokens.space2),
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onEdit,
                child: TaskColorText(
                  task.title,
                  color: task.color,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: muted ? tokens.textMuted : tokens.textPrimary,
                        decoration: muted
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                ),
              ),
            ),
            SizedBox(width: tokens.space1),
            GestureDetector(
              key: ValueKey<String>('goal_tree_${task.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpenTree,
              child: Tooltip(
                message: '查看关联树',
                child: Icon(
                  Icons.account_tree_outlined,
                  size: 13,
                  color: tokens.textSecondary,
                ),
              ),
            ),
            if (_hovered) ...<Widget>[
              SizedBox(width: tokens.space1),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDelete,
                child: Icon(
                  Icons.delete_outline,
                  size: 13,
                  color: tokens.textMuted,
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
