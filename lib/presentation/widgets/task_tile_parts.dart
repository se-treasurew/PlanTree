import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import 'period_formatters.dart';

enum TaskMenuAction {
  edit,
  deferNext,
  deferPick,
  copyNext,
  copyPick,
  toggleCancel,
  delete,
}

/// Crisp 4px-radius status checkbox atom for tasks.
class TaskStatusCheckbox extends StatelessWidget {
  const TaskStatusCheckbox({
    super.key,
    required this.status,
    required this.onTap,
  });

  final TaskStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool isDone = status == TaskStatus.done;
    final bool isCancelled = status == TaskStatus.cancelled;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: isDone ? tokens.semanticDone : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            border: Border.all(
              color: isDone
                  ? tokens.semanticDone
                  : (isCancelled ? tokens.borderSubtle : tokens.borderStrong),
              width: tokens.borderWidth,
            ),
          ),
          child: isDone
              ? Icon(Icons.check, size: 12, color: tokens.bgSurface)
              : (isCancelled
                  ? Icon(Icons.remove, size: 12, color: tokens.textMuted)
                  : null),
        ),
      ),
    );
  }
}

/// Compact wrapped metadata badge strip (parent link, schedule, defer count).
class TaskMetaBadges extends StatelessWidget {
  const TaskMetaBadges({
    super.key,
    required this.task,
    this.parentTask,
  });

  final TaskItem task;
  final TaskItem? parentTask;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final List<Widget> badges = <Widget>[];

    if (parentTask != null) {
      badges.add(
        _MetaBadge(
          label:
              '↑ ${PeriodFormatters.formatPeriodBadge(parentTask!.granularity, parentTask!.periodKey)} · ${parentTask!.title}',
          background: tokens.bgSelected,
          foreground: tokens.accentPrimary,
        ),
      );
    }
    if (task.isScheduled) {
      badges.add(
        _MetaBadge(
          label: PeriodFormatters.formatScheduleRange(
            task.startMinute!,
            task.endMinute!,
          ),
          background: tokens.bgCanvas,
          foreground: tokens.textSecondary,
        ),
      );
    }
    if (task.deferCount > 0) {
      badges.add(
        _MetaBadge(
          label: '顺延 ${task.deferCount} 次',
          background: tokens.semanticOverdueBg,
          foreground: tokens.semanticOverdue,
        ),
      );
    }
    if (task.isCancelled) {
      badges.add(
        _MetaBadge(
          label: '已取消',
          background: tokens.bgCanvas,
          foreground: tokens.textMuted,
        ),
      );
    }

    if (badges.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: tokens.space1),
      child: Wrap(
        spacing: tokens.space1,
        runSpacing: tokens.space1,
        children: badges,
      ),
    );
  }
}

/// Flat 1px-bordered popup menu button for task row actions.
class TaskTileMenuButton extends StatelessWidget {
  const TaskTileMenuButton({
    super.key,
    required this.task,
    required this.emphasized,
    required this.onSelected,
  });

  final TaskItem task;
  final bool emphasized;
  final ValueChanged<TaskMenuAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String nextLabel =
        task.granularity == Granularity.day ? '明天' : '下一周期';

    return PopupMenuButton<TaskMenuAction>(
      tooltip: '更多操作',
      elevation: 0,
      color: tokens.bgSurface,
      surfaceTintColor: tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      padding: EdgeInsets.zero,
      icon: Icon(
        Icons.more_horiz,
        size: 16,
        color: emphasized ? tokens.textPrimary : tokens.textMuted,
      ),
      onSelected: onSelected,
      itemBuilder: (BuildContext _) => <PopupMenuEntry<TaskMenuAction>>[
        const PopupMenuItem<TaskMenuAction>(
          value: TaskMenuAction.edit,
          child: Text('编辑任务'),
        ),
        PopupMenuItem<TaskMenuAction>(
          value: TaskMenuAction.deferNext,
          child: Text('顺延至$nextLabel'),
        ),
        const PopupMenuItem<TaskMenuAction>(
          value: TaskMenuAction.deferPick,
          child: Text('顺延至指定周期…'),
        ),
        PopupMenuItem<TaskMenuAction>(
          value: TaskMenuAction.copyNext,
          child: Text('复制至$nextLabel'),
        ),
        const PopupMenuItem<TaskMenuAction>(
          value: TaskMenuAction.copyPick,
          child: Text('复制至指定周期…'),
        ),
        PopupMenuItem<TaskMenuAction>(
          value: TaskMenuAction.toggleCancel,
          child: Text(task.isCancelled ? '恢复为待办' : '取消任务'),
        ),
        const PopupMenuDivider(height: 1),
        PopupMenuItem<TaskMenuAction>(
          value: TaskMenuAction.delete,
          child: Text(
            '删除任务',
            style: textTheme.bodyMedium?.copyWith(color: tokens.semanticOverdue),
          ),
        ),
      ],
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      constraints: const BoxConstraints(maxWidth: 240),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.tabular(
          Theme.of(context).textTheme.labelSmall!.copyWith(
                fontSize: 11,
                color: foreground,
              ),
        ),
      ),
    );
  }
}
