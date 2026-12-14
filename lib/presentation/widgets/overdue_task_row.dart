import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import 'linear_surface_button.dart';
import 'period_formatters.dart';
import 'task_color_mark.dart';
import 'task_context_menu.dart';

/// Compact overdue item row with one-click and right-click catch-up actions.
class OverdueTaskRow extends StatelessWidget {
  const OverdueTaskRow({
    super.key,
    required this.task,
    required this.onCompleteCatchUp,
    required this.onDeferToToday,
    required this.onDeferPickDate,
    required this.onCancelTask,
  });

  final TaskItem task;
  final VoidCallback onCompleteCatchUp;
  final VoidCallback onDeferToToday;
  final VoidCallback onDeferPickDate;
  final VoidCallback onCancelTask;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool touchTarget =
        Theme.of(context).platform == TargetPlatform.android;
    final Widget title = ConstrainedBox(
      key: ValueKey<String>('overdue_title_${task.id}'),
      constraints: BoxConstraints(
        minHeight: touchTarget ? tokens.touchTargetMin : 0,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: TaskColorText(
          task.title,
          color: task.color,
          maxLines: touchTarget ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodyMedium?.copyWith(
            color: tokens.semanticOverdue,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
    final List<Widget> actions = <Widget>[
      LinearSurfaceButton(
        key: ValueKey<String>('overdue_done_${task.id}'),
        label: '补签',
        compact: true,
        touchTarget: touchTarget,
        onTap: onCompleteCatchUp,
      ),
      LinearSurfaceButton(
        key: ValueKey<String>('overdue_defer_today_${task.id}'),
        label: task.granularity == Granularity.day
            ? '顺延今天'
            : '顺延至${PeriodFormatters.currentName(task.granularity)}',
        compact: true,
        touchTarget: touchTarget,
        onTap: onDeferToToday,
      ),
      LinearSurfaceButton(
        key: ValueKey<String>('overdue_defer_pick_${task.id}'),
        label: '改期',
        compact: true,
        touchTarget: touchTarget,
        onTap: onDeferPickDate,
      ),
      LinearSurfaceButton(
        key: ValueKey<String>('overdue_cancel_${task.id}'),
        label: task.granularity == Granularity.day ? '取消' : '取消任务',
        tooltip: '将此任务标记为已取消',
        compact: true,
        isDanger: true,
        touchTarget: touchTarget,
        onTap: onCancelTask,
      ),
    ];

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (TapUpDetails details) {
        showTaskContextMenu(
          context: context,
          globalPosition: details.globalPosition,
          task: task,
          callbacks: TaskContextMenuCallbacks(
            onToggleDone: onCompleteCatchUp,
            onDeferCurrent: onDeferToToday,
            onDeferPick: onDeferPickDate,
            onChangeStatus: (TaskStatus status) {
              if (status == TaskStatus.cancelled) onCancelTask();
            },
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 4),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space3,
          vertical: tokens.space2,
        ),
        decoration: BoxDecoration(
          color: tokens.bgCanvas,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: touchTarget || MediaQuery.textScalerOf(context).scale(12) > 16
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  title,
                  SizedBox(height: tokens.space2),
                  Wrap(
                    spacing: tokens.space1,
                    runSpacing: tokens.space2,
                    children: actions,
                  ),
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(child: title),
                  for (final Widget action in actions) ...<Widget>[
                    SizedBox(width: tokens.space1),
                    action,
                  ],
                ],
              ),
      ),
    );
  }
}
