import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_calendar_swipe.dart';
import 'mobile_day_view.dart';
import 'mobile_goal_tree.dart';
import 'mobile_period_children.dart';
import 'mobile_period_header.dart';
import 'mobile_task_row.dart';

class MobilePeriodView extends ConsumerWidget {
  const MobilePeriodView({
    super.key,
    required this.granularity,
    this.keyboardVisible = false,
  });

  final Granularity granularity;
  final bool keyboardVisible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final DateTime date = ref.watch(selectedDateProvider);
    final DateTime now = ref.watch(localClockProvider)();
    final DateTime today = PeriodKeyUtils.dateOnly(now);
    final String periodKey = granularity.periodKeyForDate(date);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
      fullScreenEditor: true,
    );
    final Widget header = MobilePeriodHeader(
      granularity: granularity,
      date: date,
      today: today,
      settings: settings,
      onCreate: () => workflow.openCreateDialog(
        initialGranularity: granularity,
        initialPeriodKey: periodKey,
      ),
    );
    final Widget content = granularity == Granularity.day
        ? MobileDayView(
            date: date,
            now: now,
            timelineEnabled: settings.dayTimelineEnabled,
            keyboardVisible: keyboardVisible,
            header: keyboardVisible ? header : null,
          )
        : ref
              .watch(allLiveTasksProvider)
              .when(
                data: (List<TaskItem> all) => _PeriodContent(
                  all: all,
                  granularity: granularity,
                  date: date,
                  today: today,
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (Object _, StackTrace _) => Center(
                  child: TextButton(
                    onPressed: () => ref.invalidate(allLiveTasksProvider),
                    child: const Text('无法读取任务，点此重试'),
                  ),
                ),
              );
    return Column(
      children: <Widget>[
        if (!keyboardVisible || granularity != Granularity.day) header,
        Expanded(
          child: AnimatedSwitcher(
            duration: context.tokens.motionFast,
            layoutBuilder:
                (Widget? currentChild, List<Widget> previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    ...previousChildren.map(
                      (Widget child) => IgnorePointer(child: child),
                    ),
                    ?currentChild,
                  ],
                ),
            child: MobileCalendarSwipe(
              key: ValueKey<String>(
                'mobile_calendar_swipe_${granularity.name}',
              ),
              granularity: granularity,
              date: date,
              enabled: !keyboardVisible,
              child: content,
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
  });

  final List<TaskItem> all;
  final Granularity granularity;
  final DateTime date;
  final DateTime today;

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
        _Heading('${granularity.label}任务'),
        if (current.isEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: tokens.space3),
            child: Text(
              '当前周期暂无任务',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.textSecondary),
            ),
          ),
        ...current.map(row),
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
