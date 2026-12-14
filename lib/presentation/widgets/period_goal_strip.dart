import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import 'linear_surface_button.dart';
import 'period_overdue_button.dart';
import 'task_color_mark.dart';
import 'task_context_menu.dart';
import 'task_period_markers.dart';
import 'task_tile_parts.dart';

/// Compact upper-goal strip shared by Week (`WEEK`), Month (`MONTH`), and
/// Year (`YEAR`) workspaces.
class PeriodGoalStrip extends StatelessWidget {
  const PeriodGoalStrip({
    super.key,
    required this.title,
    required this.granularity,
    required this.addButtonLabel,
    required this.tasks,
    required this.onAddGoal,
    required this.menuCallbacksBuilder,
  });

  final String title;
  final Granularity granularity;
  final String addButtonLabel;
  final List<TaskItem> tasks;
  final VoidCallback onAddGoal;
  final TaskContextMenuCallbacks Function(TaskItem task) menuCallbacksBuilder;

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
              SizedBox(width: tokens.space2),
              PeriodOverdueButton(granularity: granularity),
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
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.22,
                ),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: tokens.space2,
                    runSpacing: tokens.space2,
                    children: tasks
                        .map(
                          (TaskItem task) => _GoalChip(
                            task: task,
                            menuCallbacks: menuCallbacksBuilder(task),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _GoalChip extends StatefulWidget {
  const _GoalChip({required this.task, required this.menuCallbacks});

  final TaskItem task;
  final TaskContextMenuCallbacks menuCallbacks;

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
    final actions = widget.menuCallbacks;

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
            callbacks: actions,
          );
        },
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          constraints: const BoxConstraints(maxWidth: 320),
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
                onTap: actions.onToggleDone,
              ),
              SizedBox(width: tokens.space2),
              Flexible(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: actions.onEdit,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TaskColorText(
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
                      TaskPeriodMarkers(task: task),
                    ],
                  ),
                ),
              ),
              SizedBox(width: tokens.space1),
              if (task.isTodo && actions.onDeferPick != null)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.space1),
                  child: LinearSurfaceButton(
                    key: ValueKey('goal_defer_${task.id}'),
                    label: '顺延',
                    tooltip: '选择顺延目标周期',
                    compact: true,
                    onTap: actions.onDeferPick,
                  ),
                ),
              GestureDetector(
                key: ValueKey<String>('goal_tree_${task.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: actions.onOpenTree,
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
                  onTap: actions.onDelete,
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
