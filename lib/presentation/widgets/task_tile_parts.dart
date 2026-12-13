import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import 'defer_badge.dart';
import 'linear_action_target.dart';
import 'period_formatters.dart';
import 'period_range_tooltip.dart';

/// Crisp 4px-radius status checkbox atom for tasks.
class TaskStatusCheckbox extends StatelessWidget {
  const TaskStatusCheckbox({
    super.key,
    required this.status,
    this.onTap,
    this.expandTouchTarget = false,
    this.focusLabel,
  });

  final TaskStatus status;

  /// Null renders a read-only state (e.g. cancelled tasks on touch rows).
  final VoidCallback? onTap;

  /// Expands the interactive hit target to [AppTokens.touchTargetMin] while
  /// keeping the crisp 16×16 Linear visual square centered inside.
  final bool expandTouchTarget;

  /// Labels a standalone keyboard action. Touch rows own their outer semantics.
  final String? focusLabel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool isDone = status == TaskStatus.done;
    final bool isCancelled = status == TaskStatus.cancelled;

    final Widget visual = Container(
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
    );

    final Widget child = expandTouchTarget
        ? SizedBox(
            width: tokens.touchTargetMin,
            height: tokens.touchTargetMin,
            child: Center(child: visual),
          )
        : visual;

    return MouseRegion(
      cursor: onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      child: focusLabel == null
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: child,
            )
          : LinearActionTarget(
              semanticLabel: isCancelled ? '$focusLabel，已取消' : focusLabel,
              checked: isDone,
              onTap: onTap,
              child: child,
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
    this.showPeriod = false,
    this.viewHidden = false,
    this.showReminder = false,
    this.compactDefer = false,
    this.isOverdue = false,
  });

  final TaskItem task;
  final TaskItem? parentTask;

  /// Optional touch-row extras; all default off to keep desktop output stable.
  final bool showPeriod;
  final bool viewHidden;
  final bool showReminder;
  final bool compactDefer;
  final bool isOverdue;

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
    if (showPeriod) {
      badges.add(
        _MetaBadge(
          label: PeriodFormatters.formatPeriodBadge(
            task.granularity,
            task.periodKey,
          ),
          background: tokens.bgSelected,
          foreground: tokens.accentPrimary,
        ),
      );
    }
    if (viewHidden) {
      badges.add(
        _MetaBadge(
          label: '视图已隐藏',
          background: tokens.bgCanvas,
          foreground: tokens.textMuted,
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
      if (showReminder && task.remindOffsetMinutes != null) {
        badges.add(
          _MetaBadge(
            label: '提醒',
            background: tokens.bgCanvas,
            foreground: tokens.textSecondary,
          ),
        );
      }
    }
    if (compactDefer && task.deferCount > 0) {
      badges.add(DeferBadge(count: task.deferCount));
    } else if (task.deferCount > 0) {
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
    if (isOverdue) {
      badges.add(
        _MetaBadge(
          label: '逾期',
          background: tokens.semanticOverdueBg,
          foreground: tokens.semanticOverdue,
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
          Theme.of(context).textTheme.labelSmall!
              .copyWith(fontSize: 11, color: foreground),
        ),
      ),
    );
  }
}
