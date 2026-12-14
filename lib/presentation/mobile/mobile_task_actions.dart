import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/task_lifecycle_service.dart';
import '../widgets/instant_context_menu.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_color_mark.dart';
import '../widgets/task_context_menu.dart';
import '../widgets/task_workflow_helper.dart';

Granularity childGranularityFor(Granularity parent) => switch (parent) {
  Granularity.year => Granularity.month,
  Granularity.month => Granularity.week,
  Granularity.week || Granularity.day => Granularity.day,
};

/// Shared bottom-sheet action container for mobile task rows and tree nodes.
Future<void> showMobileTaskActions({
  required BuildContext context,
  required TaskItem task,
  required TaskWorkflowHelper workflow,
  VoidCallback? onOpenRelations,
  VoidCallback? onReparent,
  VoidCallback? onAddChild,
  ValueChanged<TaskItem>? onSchedule,
  ValueChanged<TaskItem>? onUnschedule,
}) async {
  final AppTokens tokens = context.tokens;
  final TaskContextMenuCallbacks callbacks = workflow.buildMenuCallbacks(
    task,
    onOpenTree: onOpenRelations,
    onReparent: onReparent,
  );
  final entries = buildTaskMenuEntries(task: task, callbacks: callbacks);
  void dispatch(TaskMenuAction action) {
    if (action == TaskMenuAction.unschedule && onUnschedule != null) {
      onUnschedule(task);
    } else {
      dispatchTaskMenuAction(action, task: task, callbacks: callbacks);
    }
  }

  final VoidCallback? action = await showModalBottomSheet<VoidCallback>(
    context: context,
    backgroundColor: tokens.bgSurface,
    elevation: 0,
    isScrollControlled: true,
    useSafeArea: true,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.radiusLg),
      ),
      side: BorderSide(width: tokens.borderWidth, color: tokens.borderSubtle),
    ),
    builder: (BuildContext sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
      ),
      child: SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.only(bottom: tokens.space2),
          children: <Widget>[
            _TaskActionSheetHeader(task: task, today: workflow.today),
            Divider(
              height: tokens.borderWidth,
              thickness: tokens.borderWidth,
              color: tokens.borderSubtle,
            ),
            if (onAddChild != null && task.granularity != Granularity.day)
              ListTile(
                key: const ValueKey<String>('mobile_task_action_add_child'),
                minTileHeight: tokens.touchTargetMin,
                leading: Icon(
                  Icons.subdirectory_arrow_right_rounded,
                  color: tokens.accentPrimary,
                ),
                title: const Text('添加子任务'),
                textColor: tokens.accentPrimary,
                onTap: () => Navigator.pop(sheetContext, onAddChild),
              ),
            if (onSchedule != null &&
                task.granularity == Granularity.day &&
                !task.isScheduled)
              ListTile(
                minTileHeight: tokens.touchTargetMin,
                leading: const Icon(Icons.schedule_outlined),
                title: const Text('安排时间'),
                textColor: tokens.textPrimary,
                iconColor: tokens.textSecondary,
                onTap: () =>
                    Navigator.pop(sheetContext, () => onSchedule(task)),
              ),
            for (final InstantMenuEntry<TaskMenuAction> entry in entries)
              switch (entry) {
                InstantMenuActionItem<TaskMenuAction>() => ListTile(
                  minTileHeight: tokens.touchTargetMin,
                  leading: Icon(entry.icon),
                  title: Text(
                    entry.value == TaskMenuAction.reparent
                        ? '更换父任务'
                        : entry.label,
                  ),
                  textColor: entry.isDanger
                      ? tokens.semanticOverdue
                      : tokens.textPrimary,
                  iconColor: entry.isDanger
                      ? tokens.semanticOverdue
                      : tokens.textSecondary,
                  onTap: () =>
                      Navigator.pop(sheetContext, () => dispatch(entry.value)),
                ),
                InstantMenuDivider<TaskMenuAction>() => Divider(
                  height: tokens.borderWidth,
                  color: tokens.borderSubtle,
                  thickness: tokens.borderWidth,
                ),
              },
          ],
        ),
      ),
    ),
  );
  if (action != null && context.mounted) action();
}

class _TaskActionSheetHeader extends StatelessWidget {
  const _TaskActionSheetHeader({required this.task, required this.today});

  final TaskItem task;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.space4,
        tokens.space2,
        tokens.space4,
        tokens.space3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: Container(
              width: 32,
              height: 4,
              margin: EdgeInsets.only(bottom: tokens.space2),
              decoration: BoxDecoration(
                color: tokens.borderStrong,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
            ),
          ),
          TaskColorText(
            task.title,
            color: task.color,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleSmall?.copyWith(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: tokens.space1),
          Text(
            [
              PeriodFormatters.formatPeriodBadge(
                task.granularity,
                task.periodKey,
              ),
              task.status.label,
              if (const TaskLifecycleService().isOverdue(task, today)) '逾期',
              if (task.isScheduled)
                PeriodFormatters.formatScheduleRange(
                  task.startMinute!,
                  task.endMinute!,
                ),
              if (task.remindOffsetMinutes case final minutes?)
                minutes == 0 ? '准点提醒' : '提前 $minutes 分钟提醒',
              if (task.deferCount > 0) PeriodFormatters.deferHistory(task),
            ].join(' · '),
            style: AppTheme.tabular(textTheme.labelSmall!)
                .copyWith(color: tokens.textSecondary),
          ),
        ],
      ),
    );
  }
}
