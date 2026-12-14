import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/task_color_mark.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_period_markers.dart';
import '../../widgets/task_tile_parts.dart';

/// Compact task card rendered inside a [WeekDayColumn].
class WeekTaskCard extends StatefulWidget {
  const WeekTaskCard({
    super.key,
    required this.task,
    required this.isOverdue,
    required this.onToggleDone,
    required this.onEdit,
    required this.onOpenTree,
    this.menuCallbacks,
  });

  final TaskItem task;
  final bool isOverdue;
  final VoidCallback onToggleDone;
  final VoidCallback onEdit;
  final VoidCallback onOpenTree;
  final TaskContextMenuCallbacks? menuCallbacks;

  @override
  State<WeekTaskCard> createState() => _WeekTaskCardState();
}

class _WeekTaskCardState extends State<WeekTaskCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem task = widget.task;
    final bool muted = task.isDone || task.isCancelled;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey<String>('week_task_${task.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onEdit,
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
                ),
          );
        },
        child: AnimatedContainer(
        duration: tokens.hoverDuration,
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space2,
          vertical: tokens.space2,
        ),
        decoration: BoxDecoration(
          color: _hovered
              ? tokens.bgHover
              : (widget.isOverdue ? tokens.semanticOverdueBg : tokens.bgSurface),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: widget.isOverdue
                ? tokens.semanticOverdue
                : (_hovered ? tokens.borderStrong : tokens.borderSubtle),
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: TaskStatusCheckbox(
                status: task.status,
                onTap: widget.onToggleDone,
              ),
            ),
            SizedBox(width: tokens.space2),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onEdit,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    TaskColorText(
                      task.title,
                      color: task.color,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: muted
                            ? tokens.textMuted
                            : (widget.isOverdue
                                ? tokens.semanticOverdue
                                : tokens.textPrimary),
                        decoration: muted
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                      ),
                    ),
                    if (task.deferCount > 0)
                      TaskPeriodMarkers(task: task),
                    if (task.isScheduled) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        PeriodFormatters.formatScheduleRange(
                          task.startMinute!,
                          task.endMinute!,
                        ),
                        style: AppTheme.tabular(
                          textTheme.labelSmall!.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            SizedBox(width: tokens.space1),
            GestureDetector(
              key: ValueKey<String>('week_task_tree_${task.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpenTree,
              child: Tooltip(
                message: '查看关联树',
                child: Icon(
                  Icons.account_tree_outlined,
                  size: 13,
                  color: _hovered ? tokens.accentPrimary : tokens.textMuted,
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
