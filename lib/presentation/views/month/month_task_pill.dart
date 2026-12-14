import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/task_color_mark.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_period_markers.dart';

class MonthTaskPill extends StatelessWidget {
  const MonthTaskPill({
    super.key,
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
        child: Row(
          children: [
            Expanded(
              child: TaskColorText(
                task.title,
                color: task.color,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: muted
                      ? tokens.textMuted
                      : (isOverdue
                            ? tokens.semanticOverdue
                            : tokens.textPrimary),
                  decoration: muted
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                ),
              ),
            ),
            if (task.deferCount > 0)
              TaskPeriodMarkers(task: task, iconsOnly: true),
          ],
        ),
      ),
    );
  }
}
