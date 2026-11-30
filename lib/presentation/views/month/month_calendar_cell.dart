import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/task_context_menu.dart';

/// Single day cell in the classic 7-column Month calendar grid.
class MonthCalendarCell extends StatefulWidget {
  const MonthCalendarCell({
    super.key,
    required this.date,
    required this.dayKey,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.isPastDay,
    required this.isLastColumn,
    required this.isLastRow,
    required this.tasks,
    required this.onTapCell,
    required this.onQuickAdd,
    required this.onTapTask,
    this.menuCallbacksBuilder,
  });

  final DateTime date;
  final String dayKey;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final bool isPastDay;
  final bool isLastColumn;
  final bool isLastRow;
  final List<TaskItem> tasks;
  final VoidCallback onTapCell;
  final VoidCallback onQuickAdd;
  final ValueChanged<TaskItem> onTapTask;
  final TaskContextMenuCallbacks Function(TaskItem task)? menuCallbacksBuilder;

  @override
  State<MonthCalendarCell> createState() => _MonthCalendarCellState();
}

class _MonthCalendarCellState extends State<MonthCalendarCell> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Color cellBg = _hovered
        ? tokens.bgHover
        : (widget.isSelected
            ? tokens.bgSelected
            : (widget.inMonth ? tokens.bgSurface : tokens.bgCanvas));
    final BorderSide divider = BorderSide(
      color: tokens.borderSubtle,
      width: tokens.borderWidth,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey<String>('month_cell_${widget.dayKey}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTapCell,
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cellBg,
            border: Border(
              right: widget.isLastColumn ? BorderSide.none : divider,
              bottom: widget.isLastRow ? BorderSide.none : divider,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildHeader(tokens, textTheme, cellBg),
              SizedBox(height: tokens.space1),
              Expanded(child: _buildTaskPreview(tokens, textTheme)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(AppTokens tokens, TextTheme textTheme, Color cellBg) {
    return Row(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: widget.isToday ? tokens.accentPrimary : cellBg,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
          ),
          child: Text(
            '${widget.date.day}',
            style: AppTheme.tabular(
              textTheme.labelMedium!.copyWith(
                fontWeight: widget.isToday ? FontWeight.w600 : FontWeight.w500,
                color: widget.isToday
                    ? tokens.bgSurface
                    : (widget.inMonth ? tokens.textPrimary : tokens.textMuted),
              ),
            ),
          ),
        ),
        const Spacer(),
        if (widget.tasks.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(right: tokens.space1),
            child: Text(
              '${widget.tasks.length}',
              style: AppTheme.tabular(
                textTheme.labelSmall!.copyWith(color: tokens.textMuted),
              ),
            ),
          ),
        GestureDetector(
          key: ValueKey<String>('month_add_day_${widget.dayKey}'),
          behavior: HitTestBehavior.opaque,
          onTap: widget.onQuickAdd,
          child: Tooltip(
            message: '新增日任务',
            child: Icon(
              Icons.add,
              size: 13,
              color: _hovered ? tokens.accentPrimary : tokens.textMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTaskPreview(AppTokens tokens, TextTheme textTheme) {
    return LayoutBuilder(
      builder: (BuildContext _, BoxConstraints constraints) {
        if (widget.tasks.isEmpty || constraints.maxHeight < 14) {
          return const SizedBox.shrink();
        }
        const double pillHeight = 18.0;
        const double pillGap = 2.0;
        final int maxSlots =
            ((constraints.maxHeight + pillGap) ~/ (pillHeight + pillGap))
                .clamp(0, 3);
        if (maxSlots == 0) {
          return Text(
            '${widget.tasks.length} 项',
            style: AppTheme.tabular(
              textTheme.labelSmall!.copyWith(color: tokens.textSecondary),
            ),
          );
        }
        final bool hasOverflow = widget.tasks.length > maxSlots;
        final int visibleCount =
            hasOverflow ? (maxSlots - 1).clamp(0, 2) : widget.tasks.length;
        final int remaining = widget.tasks.length - visibleCount;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < visibleCount; i++) ...<Widget>[
              _MonthTaskPill(
                task: widget.tasks[i],
                isOverdue: widget.isPastDay && widget.tasks[i].isTodo,
                onTap: () => widget.onTapTask(widget.tasks[i]),
                menuCallbacks:
                    widget.menuCallbacksBuilder?.call(widget.tasks[i]),
              ),
              if (i < visibleCount - 1 || hasOverflow)
                const SizedBox(height: pillGap),
            ],
            if (hasOverflow)
              Text(
                '+$remaining 项',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.tabular(
                  textTheme.labelSmall!.copyWith(color: tokens.textSecondary),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _MonthTaskPill extends StatelessWidget {
  const _MonthTaskPill({
    required this.task,
    required this.isOverdue,
    required this.onTap,
    this.menuCallbacks,
  });

  final TaskItem task;
  final bool isOverdue;
  final VoidCallback onTap;
  final TaskContextMenuCallbacks? menuCallbacks;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool muted = task.isDone || task.isCancelled;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onSecondaryTapUp: menuCallbacks == null
          ? null
          : (TapUpDetails details) {
              showTaskContextMenu(
                context: context,
                globalPosition: details.globalPosition,
                task: task,
                callbacks: menuCallbacks!,
              );
            },
      child: Container(
        height: 18,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: isOverdue
              ? tokens.semanticOverdueBg
              : (muted ? tokens.bgCanvas : tokens.bgSelected),
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
        child: Text(
          task.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: muted
                    ? tokens.textMuted
                    : (isOverdue ? tokens.semanticOverdue : tokens.textPrimary),
                decoration:
                    muted ? TextDecoration.lineThrough : TextDecoration.none,
              ),
        ),
      ),
    );
  }
}
