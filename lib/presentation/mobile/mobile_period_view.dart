import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../widgets/overdue_collapsible_bar.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_goal_tree.dart';
import 'mobile_period_children.dart';
import 'mobile_period_header.dart';
import 'mobile_task_row.dart';

class MobilePeriodView extends ConsumerWidget {
  const MobilePeriodView({super.key, required this.granularity});

  final Granularity granularity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final DateTime date = ref.watch(selectedDateProvider);
    final DateTime today = PeriodKeyUtils.dateOnly(
      ref.watch(localClockProvider)(),
    );
    final String periodKey = granularity.periodKeyForDate(date);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
    );
    final AsyncValue<List<TaskItem>> tasks = ref.watch(allLiveTasksProvider);
    return Column(
      children: <Widget>[
        MobilePeriodHeader(
          granularity: granularity,
          date: date,
          today: today,
          settings: settings,
          onCreate: () => workflow.openCreateDialog(
            initialGranularity: granularity,
            initialPeriodKey: periodKey,
          ),
        ),
        Expanded(
          child: tasks.when(
            data: (List<TaskItem> all) => _PeriodContent(
              all: all,
              granularity: granularity,
              date: date,
              today: today,
              showSchedule: settings.dayTimelineEnabled,
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (Object _, StackTrace _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(allLiveTasksProvider),
                child: const Text('无法读取任务，点此重试'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PeriodContent extends ConsumerWidget {
  const _PeriodContent({
    required this.all,
    required this.granularity,
    required this.date,
    required this.today,
    required this.showSchedule,
  });

  final List<TaskItem> all;
  final Granularity granularity;
  final DateTime date;
  final DateTime today;
  final bool showSchedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final String periodKey = granularity.periodKeyForDate(date);
    final List<TaskItem> current = all
        .where(
          (TaskItem task) =>
              task.granularity == granularity && task.periodKey == periodKey,
        )
        .toList();
    final bool isDay = granularity == Granularity.day;
    final List<TaskItem> unscheduled = isDay && showSchedule
        ? current.where((TaskItem task) => !task.isScheduled).toList()
        : current;
    final List<TaskItem> scheduled = isDay && showSchedule
        ? (current.where((TaskItem task) => task.isScheduled).toList()..sort(
            (TaskItem left, TaskItem right) =>
                left.startMinute!.compareTo(right.startMinute!),
          ))
        : const <TaskItem>[];
    MobileTaskRow row(TaskItem task) => MobileTaskRow(
      task: task,
      anchorDate: date,
      today: today,
      onOpenRelations: () => showMobileTaskRelations(context, task, today),
    );
    return ListView(
      key: PageStorageKey<String>('mobile_${granularity.name}_$periodKey'),
      padding: EdgeInsets.all(tokens.space3),
      children: <Widget>[
        _Heading(
          isDay ? (showSchedule ? '待排期' : '当日任务') : '${granularity.label}任务',
        ),
        if (unscheduled.isEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: tokens.space3),
            child: Text(
              isDay && showSchedule ? '暂无待排期任务' : '当前周期暂无任务',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.textSecondary),
            ),
          ),
        ...unscheduled.map(row),
        if (isDay && showSchedule && scheduled.isNotEmpty) ...<Widget>[
          const _Heading('已排期'),
          ...scheduled.map(row),
        ],
        if (isDay)
          _MobileOverdue(date: date, today: today)
        else
          MobilePeriodChildren(
            granularity: granularity,
            date: date,
            today: today,
            tasks: all,
          ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.space1,
        tokens.space2,
        tokens.space1,
        tokens.space3,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(color: tokens.textSecondary),
      ),
    );
  }
}

class _MobileOverdue extends ConsumerWidget {
  const _MobileOverdue({required this.date, required this.today});

  final DateTime date;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
    );
    return OverdueCollapsibleBar(
      page: ref.watch(overdueDayPageProvider),
      expanded: ref.watch(overdueExpandedProvider),
      onToggleExpanded: ref.read(overdueExpandedProvider.notifier).toggle,
      onLoadMore: ref.read(overdueExpansionStepsProvider.notifier).loadMore,
      onCompleteCatchUp: (TaskItem task) =>
          workflow.runAction(() => actions.setStatus(task.id, TaskStatus.done)),
      onDeferToToday: (TaskItem task) => workflow.runAction(
        () =>
            actions.deferTask(task.id, Granularity.day.periodKeyForDate(today)),
      ),
      onDeferPickDate: workflow.handleDeferPick,
      onCancelTask: (TaskItem task) => workflow.runAction(
        () => actions.setStatus(task.id, TaskStatus.cancelled),
      ),
    );
  }
}
