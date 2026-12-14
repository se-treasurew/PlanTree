import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../../domain/services/period_calendar_service.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_calendar_swipe.dart';
import 'mobile_day_view.dart';
import 'mobile_period_children.dart';
import 'mobile_period_header.dart';

class MobilePeriodView extends ConsumerWidget {
  const MobilePeriodView({
    super.key,
    required this.granularity,
    this.keyboardVisible = false,
  });

  final Granularity granularity;
  final bool keyboardVisible;

  String? _activity(PeriodCalendar? calendar) {
    if (calendar == null) return null;
    if (granularity == Granularity.month) {
      final active = calendar.days.where((day) => day.tasks.isNotEmpty).length;
      return '${calendar.days.length} 天 · $active 天有任务';
    }
    if (granularity == Granularity.year) {
      final active = calendar.months
          .where(
            (month) =>
                month.tasks.isNotEmpty ||
                month.days.any((day) => day.tasks.isNotEmpty),
          )
          .length;
      return '12 个月 · $active 个月有任务';
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final DateTime date = ref.watch(selectedDateProvider);
    final DateTime now = ref.watch(localClockProvider)();
    final DateTime today = ref.watch(localCalendarDayProvider);
    final String periodKey = granularity.periodKeyForDate(date);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
      fullScreenEditor: true,
    );
    final calendar = granularity == Granularity.day
        ? null
        : ref
              .watch(allLiveTasksProvider)
              .whenData(
                (tasks) => PeriodCalendarService.build(
                  tasks: tasks,
                  granularity: granularity,
                  date: date,
                  today: today,
                ),
              );
    // The Scaffold consumes viewInsets before laying out its body. Share the
    // keyboard state captured by MobileWorkspace with both rows.
    final compactEntry =
        keyboardVisible &&
        granularity == Granularity.day &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final Widget header = MobilePeriodHeader(
      compactEntry: compactEntry,
      activity: _activity(calendar?.value),
      granularity: granularity,
      date: date,
      today: today,
      settings: settings,
      onCreate: () => workflow.openCreateDialog(
        initialGranularity: granularity,
        initialPeriodKey: periodKey,
      ),
    );
    final Widget content = calendar == null
        ? MobileDayView(
            compactEntry: compactEntry,
            date: date,
            now: now,
            timelineEnabled: settings.dayTimelineEnabled,
            keyboardVisible: keyboardVisible,
            header: keyboardVisible ? header : null,
          )
        : calendar.when(
            data: (snapshot) => MobilePeriodChildren(
              key: ValueKey(periodKey),
              calendar: snapshot,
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
