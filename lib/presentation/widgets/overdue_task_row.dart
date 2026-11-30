import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import 'linear_surface_button.dart';
import 'task_context_menu.dart';

/// Compact overdue item row with one-click & right-click catch-up, defer, and
/// cancel actions.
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

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (TapUpDetails details) {
        showTaskContextMenu(
          context: context,
          globalPosition: details.globalPosition,
          task: task,
          callbacks: TaskContextMenuCallbacks(
            onToggleDone: onCompleteCatchUp,
            onDeferToday: onDeferToToday,
            onDeferPick: onDeferPickDate,
            onChangeStatus: (TaskStatus s) {
              if (s == TaskStatus.cancelled) {
                onCancelTask();
              }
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
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: tokens.semanticOverdue,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          SizedBox(width: tokens.space2),
          LinearSurfaceButton(
            key: ValueKey<String>('overdue_done_${task.id}'),
            label: '补签',
            compact: true,
            onTap: onCompleteCatchUp,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: ValueKey<String>('overdue_defer_today_${task.id}'),
            label: '顺延今天',
            compact: true,
            onTap: onDeferToToday,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: ValueKey<String>('overdue_defer_pick_${task.id}'),
            label: '改期',
            compact: true,
            onTap: onDeferPickDate,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: ValueKey<String>('overdue_cancel_${task.id}'),
            label: '取消',
            compact: true,
            isDanger: true,
            onTap: onCancelTask,
          ),
        ],
      ),
      ),
    );
  }
}
