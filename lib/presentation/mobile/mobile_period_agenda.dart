import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_day_schedule_actions.dart';
import 'mobile_task_relations_dialog.dart';
import 'mobile_task_row.dart';

/// Shared by the inline week agenda and the date / month detail sheet.
class MobileAgendaHeading extends ConsumerWidget {
  const MobileAgendaHeading({
    super.key,
    required this.date,
    required this.today,
    required this.granularity,
    required this.count,
    this.next,
    this.onOpen,
    this.onClose,
  });

  final DateTime date, today;
  final Granularity granularity;
  final int count;
  final Granularity? next;
  final VoidCallback? onOpen, onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    final period = granularity.periodKeyForDate(date);
    final title = granularity == Granularity.day
        ? '${date.month}月${date.day}日 · ${PeriodFormatters.weekdayZh(date.weekday)}'
        : '${date.year}年${date.month}月';
    final target = next;
    final touchStyle = IconButton.styleFrom(
      minimumSize: Size.square(tokens.touchTargetMin),
      visualDensity: VisualDensity.standard,
    );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: tokens.space4,
        end: tokens.space1,
        top: tokens.space1,
        bottom: tokens.space1,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTheme.tabular(type.titleSmall!)),
                Text(
                  '${date == today && granularity == Granularity.day ? "今天 · " : ""}$count 项任务',
                  style: AppTheme.tabular(type.bodySmall!)
                      .copyWith(color: tokens.textSecondary),
                ),
              ],
            ),
          ),
          if (target != null && onOpen != null)
            TextButton(
              key: const ValueKey('mobile_agenda_open'),
              style: TextButton.styleFrom(
                minimumSize: Size.square(tokens.touchTargetMin),
                padding: EdgeInsets.symmetric(horizontal: tokens.space1),
              ),
              onPressed: onOpen,
              child: Text('${target.label}视图'),
            ),
          IconButton(
            key: const ValueKey('mobile_agenda_add'),
            tooltip: '新建${granularity.label}任务',
            style: touchStyle,
            color: tokens.accentPrimary,
            icon: const Icon(Icons.add),
            onPressed: () =>
                TaskWorkflowHelper(
                  context: context,
                  ref: ref,
                  anchorDate: date,
                  today: today,
                  fullScreenEditor: true,
                ).openCreateDialog(
                  initialGranularity: granularity,
                  initialPeriodKey: period,
                ),
          ),
          if (onClose != null)
            IconButton(
              onPressed: onClose,
              style: touchStyle,
              color: tokens.textSecondary,
              tooltip: '关闭周期详情',
              icon: const Icon(Icons.close),
            ),
        ],
      ),
    );
  }
}

class MobilePeriodTasks extends ConsumerWidget {
  const MobilePeriodTasks({
    super.key,
    required this.tasks,
    required this.date,
    required this.today,
    required this.emptyText,
  });

  final List<TaskItem> tasks;
  final DateTime date, today;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final schedule = MobileDayScheduleActions(
      TaskWorkflowHelper(
        context: context,
        ref: ref,
        anchorDate: date,
        today: today,
        fullScreenEditor: true,
      ),
    );
    return SliverPadding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space3,
        vertical: tokens.space1,
      ),
      sliver: tasks.isEmpty
          ? SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(tokens.space2),
                child: Text(
                  emptyText,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: tokens.textSecondary),
                ),
              ),
            )
          : SliverList.builder(
              itemCount: tasks.length,
              itemBuilder: (context, index) {
                final task = tasks[index];
                final day = task.granularity == Granularity.day;
                return MobileTaskRow(
                  key: ValueKey(task.id),
                  task: task,
                  anchorDate: date,
                  today: today,
                  onOpenRelations: () =>
                      showMobileTaskRelations(context, task, today),
                  onSchedule: day ? schedule.pickFor : null,
                  onUnschedule: day
                      ? (task) => schedule.apply(task, null, null)
                      : null,
                );
              },
            ),
    );
  }
}
