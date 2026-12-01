import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import 'period_formatters.dart';
import 'period_range_tooltip.dart';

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
        PeriodRangeTooltip(
          granularity: parentTask!.granularity,
          periodKey: parentTask!.periodKey,
          child: _MetaBadge(
            label:
                '↑ ${PeriodFormatters.formatPeriodBadge(parentTask!.granularity, parentTask!.periodKey)} · ${parentTask!.title}',
            background: tokens.bgSelected,
            foreground: tokens.accentPrimary,
          ),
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
