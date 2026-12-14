import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/task_color_mark.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_period_markers.dart';
import '../../widgets/task_tile_parts.dart';

/// Single month summary card inside the 4×3 Year View grid.
class YearMonthCard extends StatefulWidget {
  const YearMonthCard({
    super.key,
    required this.month,
    required this.monthKey,
    required this.isCurrentMonth,
    required this.tasks,
    required this.onOpenMonth,
    required this.onQuickAdd,
    required this.onToggleDone,
    required this.onEdit,
    required this.onOpenTree,
    this.menuCallbacksBuilder,
  });

  final int month;
  final String monthKey;
  final bool isCurrentMonth;
  final List<TaskItem> tasks;
  final VoidCallback onOpenMonth;
  final VoidCallback onQuickAdd;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem> onEdit;
  final ValueChanged<TaskItem> onOpenTree;
  final TaskContextMenuCallbacks Function(TaskItem task)? menuCallbacksBuilder;

  @override
  State<YearMonthCard> createState() => _YearMonthCardState();
}

class _YearMonthCardState extends State<YearMonthCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final List<TaskItem> visibleTasks = widget.tasks.take(3).toList();
    final int overflowCount = widget.tasks.length - visibleTasks.length;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey<String>('year_month_card_${widget.monthKey}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpenMonth,
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: EdgeInsets.all(tokens.space3),
          decoration: BoxDecoration(
            color: _hovered ? tokens.bgHover : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: widget.isCurrentMonth
                  ? tokens.accentPrimary
                  : (_hovered ? tokens.borderStrong : tokens.borderSubtle),
              width: tokens.borderWidth,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    '${widget.month.toString().padLeft(2, '0')}月',
                    style: AppTheme.tabular(
                      textTheme.bodyLarge!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: widget.isCurrentMonth
                            ? tokens.accentPrimary
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
                  if (widget.isCurrentMonth) ...<Widget>[
                    SizedBox(width: tokens.space1),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.bgSelected,
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                      ),
                      child: Text(
                        '本月',
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.accentPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    '${widget.tasks.length}',
                    style: AppTheme.tabular(
                      textTheme.labelSmall!.copyWith(color: tokens.textMuted),
                    ),
                  ),
                  SizedBox(width: tokens.space1),
                  GestureDetector(
                    key: ValueKey<String>('year_add_month_${widget.monthKey}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onQuickAdd,
                    child: Tooltip(
                      message: '新增月目标',
                      child: Icon(
                        Icons.add,
                        size: 14,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.space2),
              if (visibleTasks.isEmpty)
                Text(
                  '暂无月目标',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                )
              else
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final TaskItem task in visibleTasks)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onSecondaryTapUp:
                                widget.menuCallbacksBuilder == null
                                    ? null
                                    : (TapUpDetails details) {
                                        showTaskContextMenu(
                                          context: context,
                                          globalPosition:
                                              details.globalPosition,
                                          task: task,
                                          callbacks: widget
                                              .menuCallbacksBuilder!(task),
                                        );
                                      },
                            child: Row(
                              children: <Widget>[
                                TaskStatusCheckbox(
                                  status: task.status,
                                  onTap: () => widget.onToggleDone(task),
                                ),
                                SizedBox(width: tokens.space2),
                                Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => widget.onEdit(task),
                                    child: TaskColorText(
                                      task.title,
                                      color: task.color,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: (task.isDone || task.isCancelled)
                                            ? tokens.textMuted
                                            : tokens.textPrimary,
                                        decoration:
                                            (task.isDone || task.isCancelled)
                                                ? TextDecoration.lineThrough
                                                : TextDecoration.none,
                                      ),
                                    ),
                                  ),
                                ),
                                TaskPeriodMarkers(task: task, iconsOnly: true),
                                SizedBox(width: tokens.space1),
                                GestureDetector(
                                  key: ValueKey<String>(
                                    'year_month_task_tree_${task.id}',
                                  ),
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => widget.onOpenTree(task),
                                  child: Icon(
                                    Icons.account_tree_outlined,
                                    size: 12,
                                    color: tokens.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (overflowCount > 0)
                        Text(
                          '+$overflowCount 项月目标',
                          style: AppTheme.tabular(
                            textTheme.labelSmall!.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
