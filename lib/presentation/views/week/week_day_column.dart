import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/task_context_menu.dart';
import 'week_task_card.dart';

/// Single day column inside the Monday–Sunday 7-column Week View board.
class WeekDayColumn extends StatefulWidget {
  const WeekDayColumn({
    super.key,
    required this.date,
    required this.dayKey,
    required this.isToday,
    required this.isSelected,
    required this.isPastDay,
    required this.tasks,
    required this.isLastColumn,
    required this.onOpenDay,
    required this.onQuickAdd,
    required this.onToggleDone,
    required this.onEdit,
    required this.onOpenTree,
    this.monthBoundaryLabel,
    this.emphasizeLeftBorder = false,
    this.menuCallbacksBuilder,
  });

  final DateTime date;
  final String dayKey;
  final bool isToday;
  final bool isSelected;
  final bool isPastDay;
  final List<TaskItem> tasks;
  final bool isLastColumn;
  final String? monthBoundaryLabel;
  final bool emphasizeLeftBorder;
  final VoidCallback onOpenDay;
  final VoidCallback onQuickAdd;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem> onEdit;
  final ValueChanged<TaskItem> onOpenTree;
  final TaskContextMenuCallbacks Function(TaskItem task)? menuCallbacksBuilder;

  @override
  State<WeekDayColumn> createState() => _WeekDayColumnState();
}

class _WeekDayColumnState extends State<WeekDayColumn> {
  bool _headerHovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: widget.isToday ? tokens.bgSelected : tokens.bgSurface,
        border: Border(
          left: widget.emphasizeLeftBorder
              ? BorderSide(color: tokens.borderStrong, width: tokens.borderWidth)
              : BorderSide.none,
          right: widget.isLastColumn
              ? BorderSide.none
              : BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _headerHovered = true),
            onExit: (_) => setState(() => _headerHovered = false),
            child: GestureDetector(
              key: ValueKey<String>('week_day_header_${widget.dayKey}'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onOpenDay,
              child: AnimatedContainer(
                duration: tokens.hoverDuration,
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.space2,
                  vertical: tokens.space2,
                ),
                decoration: BoxDecoration(
                  color: _headerHovered
                      ? tokens.bgHover
                      : (widget.isSelected
                          ? tokens.bgSelected
                          : tokens.bgCanvas),
                  border: Border(
                    bottom: BorderSide(
                      color: widget.isToday
                          ? tokens.accentPrimary
                          : tokens.borderSubtle,
                      width: tokens.borderWidth,
                    ),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          Text(
                            PeriodFormatters.weekdayZh(widget.date.weekday),
                            key: ValueKey<String>(
                              'week_day_weekday_${widget.dayKey}',
                            ),
                            style: textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: widget.isToday
                                  ? tokens.accentPrimary
                                  : tokens.textSecondary,
                            ),
                          ),
                          SizedBox(width: tokens.space1),
                          Flexible(
                            child: Text(
                              PeriodFormatters.formatMonthDay(widget.date),
                              key: ValueKey<String>(
                                'week_day_date_${widget.dayKey}',
                              ),
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.tabular(
                                textTheme.labelSmall!.copyWith(
                                  color: widget.isToday
                                      ? tokens.accentPrimary
                                      : tokens.textMuted,
                                ),
                              ),
                            ),
                          ),
                          if (widget.monthBoundaryLabel != null) ...<Widget>[
                            SizedBox(width: tokens.space1),
                            Container(
                              key: ValueKey<String>(
                                'week_month_boundary_${widget.dayKey}',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.bgSelected,
                                borderRadius:
                                    BorderRadius.circular(tokens.radiusSm),
                              ),
                              child: Text(
                                widget.monthBoundaryLabel!,
                                style: AppTheme.tabular(
                                  textTheme.labelSmall!.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.accentPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    GestureDetector(
                      key: ValueKey<String>('week_add_day_${widget.dayKey}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onQuickAdd,
                      child: Tooltip(
                        message: '新增日任务',
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.add,
                            size: 14,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              key: ValueKey<String>('week_day_body_${widget.dayKey}'),
              behavior: HitTestBehavior.translucent,
              onTap: widget.onOpenDay,
              child: widget.tasks.isEmpty
                  ? Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: EdgeInsets.all(tokens.space3),
                        child: Text(
                          '无日任务',
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.all(tokens.space2),
                      itemCount: widget.tasks.length,
                      separatorBuilder: (BuildContext _, int _) =>
                          SizedBox(height: tokens.space1),
                      itemBuilder: (BuildContext _, int index) {
                        final TaskItem task = widget.tasks[index];
                        return WeekTaskCard(
                          task: task,
                          isOverdue: widget.isPastDay && task.isTodo,
                          onToggleDone: () => widget.onToggleDone(task),
                          onEdit: () => widget.onEdit(task),
                          onOpenTree: () => widget.onOpenTree(task),
                          menuCallbacks: widget.menuCallbacksBuilder?.call(task),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
