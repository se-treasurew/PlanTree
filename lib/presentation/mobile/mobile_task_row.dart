import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../widgets/instant_context_menu.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_context_menu.dart';
import '../widgets/task_workflow_helper.dart';

class MobileTaskRow extends ConsumerWidget {
  const MobileTaskRow({
    super.key,
    required this.task,
    required this.anchorDate,
    required this.today,
    this.showPeriod = false,
    this.viewHidden = false,
    this.onOpenRelations,
  });

  final TaskItem task;
  final DateTime anchorDate;
  final DateTime today;
  final bool showPeriod;
  final bool viewHidden;
  final VoidCallback? onOpenRelations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme type = Theme.of(context).textTheme;
    final TaskItem? parent = ref.watch(liveTasksByIdProvider)[task.parentId];
    final bool overdue = ref
        .watch(taskLifecycleServiceProvider)
        .isOverdue(task, today);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: anchorDate,
      today: today,
    );
    final List<String> metadata = <String>[
      if (showPeriod)
        PeriodFormatters.formatPeriodBadge(task.granularity, task.periodKey),
      if (viewHidden) '视图已隐藏',
      if (task.isScheduled)
        PeriodFormatters.formatScheduleRange(
          task.startMinute!,
          task.endMinute!,
        ),
      if (task.isScheduled && task.remindOffsetMinutes != null) '提醒',
      if (task.isCancelled) '已取消',
      if (overdue) '逾期',
      if (task.deferCount > 0) '顺延 ${task.deferCount} 次',
    ];
    final Color titleColor = task.isCancelled || task.isDone || viewHidden
        ? tokens.textSecondary
        : tokens.textPrimary;
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.space2),
      child: Material(
        color: tokens.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          side: BorderSide(
            width: tokens.borderWidth,
            color: tokens.borderSubtle,
          ),
        ),
        child: Row(
          children: <Widget>[
            if (!task.isCancelled)
              IconButton(
                key: ValueKey<String>('mobile_task_status_${task.id}'),
                tooltip: task.isDone ? '恢复待办' : '完成任务',
                color: task.isDone ? tokens.semanticDone : tokens.textSecondary,
                onPressed: () => workflow.runAction(
                  () => ref.read(taskActionsProvider).toggleDone(task),
                ),
                icon: Icon(
                  task.isDone
                      ? Icons.check_box_outlined
                      : Icons.check_box_outline_blank,
                ),
              )
            else
              SizedBox(
                width: 48,
                child: Icon(
                  Icons.block_outlined,
                  color: tokens.textMuted,
                  size: 21,
                ),
              ),
            Expanded(
              child: InkWell(
                key: ValueKey<String>('mobile_task_edit_${task.id}'),
                onTap: () => workflow.openEditDialog(task),
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: EdgeInsets.symmetric(vertical: tokens.space2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: type.bodyMedium?.copyWith(
                          color: titleColor,
                          decoration: task.isDone
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (metadata.isNotEmpty)
                        Text(
                          metadata.join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabular(type.labelSmall!).copyWith(
                            color: overdue
                                ? tokens.semanticOverdue
                                : tokens.textSecondary,
                          ),
                        ),
                      if (parent != null)
                        Text(
                          '上级目标  ${parent.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.labelSmall?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              key: ValueKey<String>('mobile_task_menu_${task.id}'),
              tooltip: '更多任务操作',
              color: tokens.textSecondary,
              onPressed: () => _showActions(context, workflow),
              icon: const Icon(Icons.more_horiz),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showActions(
    BuildContext context,
    TaskWorkflowHelper workflow,
  ) async {
    final AppTokens tokens = context.tokens;
    final TaskContextMenuCallbacks callbacks = workflow.buildMenuCallbacks(
      task,
      onOpenTree: onOpenRelations,
    );
    final List<InstantMenuEntry<TaskMenuAction>> entries = buildTaskMenuEntries(
      task: task,
      callbacks: callbacks,
    );
    final TaskMenuAction? action = await showModalBottomSheet<TaskMenuAction>(
      context: context,
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
        side: BorderSide(width: tokens.borderWidth, color: tokens.borderSubtle),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.symmetric(vertical: tokens.space2),
          children: <Widget>[
            for (final InstantMenuEntry<TaskMenuAction> entry in entries)
              switch (entry) {
                InstantMenuActionItem<TaskMenuAction>() => ListTile(
                  leading: Icon(entry.icon),
                  title: Text(entry.label),
                  textColor: entry.isDanger
                      ? tokens.semanticOverdue
                      : tokens.textPrimary,
                  iconColor: entry.isDanger
                      ? tokens.semanticOverdue
                      : tokens.textSecondary,
                  onTap: () => Navigator.of(sheetContext).pop(entry.value),
                ),
                InstantMenuDivider<TaskMenuAction>() => Divider(
                  color: tokens.borderSubtle,
                  thickness: tokens.borderWidth,
                ),
              },
          ],
        ),
      ),
    );
    if (action != null && context.mounted) {
      dispatchTaskMenuAction(action, task: task, callbacks: callbacks);
    }
  }
}
