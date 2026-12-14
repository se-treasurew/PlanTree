import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/overdue_day_page.dart';
import '../../domain/models/task_item.dart';
import 'linear_action_target.dart';
import 'linear_surface_button.dart';
import 'overdue_task_row.dart';

/// Default-collapsed bottom overdue bar for Day View.
///
/// Expands to show the most recent 3 days by default and progressively loads
/// earlier overdue tasks in effective 7-day windows via "查看更多".
class OverdueCollapsibleBar extends StatefulWidget {
  const OverdueCollapsibleBar({
    super.key,
    required this.page,
    this.inline = false,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onLoadMore,
    required this.onCompleteCatchUp,
    required this.onDeferToToday,
    required this.onDeferPickDate,
    required this.onCancelTask,
  });

  final OverdueDayPage page;
  final bool inline;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onLoadMore;
  final ValueChanged<TaskItem> onCompleteCatchUp;
  final ValueChanged<TaskItem> onDeferToToday;
  final ValueChanged<TaskItem> onDeferPickDate;
  final ValueChanged<TaskItem> onCancelTask;

  @override
  State<OverdueCollapsibleBar> createState() => _OverdueCollapsibleBarState();
}

class _OverdueCollapsibleBarState extends State<OverdueCollapsibleBar> {
  bool _headerHovered = false;

  String get _collapsedBadgeText {
    final OverdueDayPage page = widget.page;
    return page.hasOlderThanThreeDays
        ? '${page.recentThreeDayCount}+'
        : '${page.recentThreeDayCount}';
  }

  @override
  Widget build(BuildContext context) {
    final OverdueDayPage page = widget.page;
    if (page.totalOverdueCount == 0) {
      return const SizedBox.shrink();
    }

    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool touchTarget =
        Theme.of(context).platform == TargetPlatform.android;

    return Container(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          top: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _headerHovered = true),
            onExit: (_) => setState(() => _headerHovered = false),
            child: LinearActionTarget(
              key: const ValueKey<String>('overdue_bar_toggle'),
              onTap: widget.onToggleExpanded,
              child: AnimatedContainer(
                duration: tokens.hoverDuration,
                height: touchTarget ? null : 40,
                constraints: touchTarget
                    ? BoxConstraints(minHeight: tokens.touchTargetMin)
                    : null,
                padding: EdgeInsets.symmetric(horizontal: tokens.space4),
                color: _headerHovered
                    ? tokens.semanticOverdueBg
                    : tokens.semanticOverdueBg.withValues(alpha: 0.72),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: tokens.semanticOverdue,
                        shape: BoxShape.circle,
                      ),
                    ),
                    SizedBox(width: tokens.space2),
                    Text(
                      '近期逾期',
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.semanticOverdue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: tokens.space2),
                    Container(
                      key: const ValueKey<String>('overdue_count_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.bgSurface,
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        border: Border.all(
                          color: tokens.semanticOverdue.withValues(alpha: 0.35),
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: Text(
                        _collapsedBadgeText,
                        style: AppTheme.tabular(
                          textTheme.labelSmall!.copyWith(
                            color: tokens.semanticOverdue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        widget.expanded ? '收起' : '展开处理',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.semanticOverdue,
                        ),
                      ),
                    ),
                    SizedBox(width: tokens.space1),
                    Icon(
                      widget.expanded
                          ? Icons.keyboard_arrow_down
                          : Icons.keyboard_arrow_up,
                      size: 16,
                      color: tokens.semanticOverdue,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (widget.expanded)
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: widget.inline ? double.infinity : 260,
                ),
                child: ListView(
                  shrinkWrap: true,
                  primary: false,
                  physics: widget.inline
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  padding: EdgeInsets.all(tokens.space3),
                  children: <Widget>[
                    if (page.groups.isEmpty && page.hasMoreEarlier)
                      Padding(
                        padding: EdgeInsets.only(bottom: tokens.space2),
                        child: Text(
                          '最近 3 天无逾期任务，存在 ${page.earlierRemainingCount} 条更早未完成日任务。',
                          style: AppTheme.tabular(textTheme.bodySmall!),
                        ),
                      ),
                    for (final OverdueDayGroup group
                        in page.groups) ...<Widget>[
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: tokens.space1),
                        child: Text(
                          '${group.periodKey} · 逾期 ${group.daysOverdue} 天',
                          style: AppTheme.tabular(
                            textTheme.titleSmall!.copyWith(
                              color: tokens.semanticOverdue,
                            ),
                          ),
                        ),
                      ),
                      for (final TaskItem task in group.tasks)
                        OverdueTaskRow(
                          task: task,
                          onCompleteCatchUp: () =>
                              widget.onCompleteCatchUp(task),
                          onDeferToToday: () => widget.onDeferToToday(task),
                          onDeferPickDate: () => widget.onDeferPickDate(task),
                          onCancelTask: () => widget.onCancelTask(task),
                        ),
                      SizedBox(height: tokens.space2),
                    ],
                    if (page.hasMoreEarlier)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: LinearSurfaceButton(
                          key: const ValueKey<String>(
                            'overdue_load_more_button',
                          ),
                          icon: Icons.history,
                          label: '查看更多（还有 ${page.earlierRemainingCount} 条更早任务）',
                          compact: true,
                          touchTarget: touchTarget,
                          onTap: widget.onLoadMore,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
