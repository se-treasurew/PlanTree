import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../../domain/services/period_calendar_service.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../widgets/overdue_collapsible_bar.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_day_controls.dart';
import 'mobile_day_list.dart';
import 'mobile_day_schedule_actions.dart';
import 'mobile_day_timeline.dart';
import 'mobile_quick_day_entry.dart';
import 'mobile_task_relations_dialog.dart';
import 'mobile_task_row.dart';

class MobileDayView extends ConsumerStatefulWidget {
  const MobileDayView({
    super.key,
    required this.date,
    required this.now,
    required this.timelineEnabled,
    required this.keyboardVisible,
    this.compactEntry = false,
    this.header,
  });

  final DateTime date;
  final DateTime now;
  final bool timelineEnabled;
  final bool keyboardVisible;
  final bool compactEntry;
  final Widget? header;

  @override
  ConsumerState<MobileDayView> createState() => _MobileDayViewState();
}

class _MobileDayViewState extends ConsumerState<MobileDayView> {
  final FocusNode _quickEntryFocus = FocusNode();
  bool _showTimeline = false;

  @override
  void dispose() {
    _quickEntryFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MobileDayView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.timelineEnabled) _showTimeline = false;
  }

  @override
  Widget build(BuildContext context) {
    final DateTime date = widget.date;
    final DateTime today = PeriodKeyUtils.dateOnly(widget.now);
    final String day = Granularity.day.periodKeyForDate(date);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
      fullScreenEditor: true,
    );
    final MobileDayScheduleActions schedule = MobileDayScheduleActions(
      workflow,
    );
    final AsyncValue<List<TaskItem>> tasks = ref.watch(
      selectedDayTasksProvider,
    );
    final Widget content = tasks.when(
      data: (List<TaskItem> all) {
        final ordered = all.toList()..sort(PeriodCalendarService.compareTasks);
        final scheduled = ordered.where((task) => task.isScheduled).toList();
        if (_showTimeline) {
          return ListenableBuilder(
            key: const ValueKey<String>('day_timeline'),
            listenable: _quickEntryFocus,
            builder: (BuildContext context, Widget? child) => MobileDayTimeline(
              date: date,
              today: widget.now,
              scheduled: scheduled,
              allowBlankCreate:
                  !widget.keyboardVisible && !_quickEntryFocus.hasFocus,
              onCreate: (int start, int end) => unawaited(
                workflow.openCreateDialog(
                  initialPeriodKey: day,
                  initialStartMinute: start,
                  initialEndMinute: end,
                ),
              ),
              onEdit: (TaskItem task) =>
                  unawaited(workflow.openEditDialog(task)),
              onSchedule: (TaskItem task, int start, int end) =>
                  unawaited(schedule.apply(task, start, end)),
              onUnschedule: (TaskItem task) =>
                  unawaited(schedule.apply(task, null, null)),
            ),
          );
        }
        return MobileDayList(
          key: const ValueKey<String>('day_list'),
          day: day,
          all: ordered,
          scheduled: scheduled,
          groupSchedule: widget.timelineEnabled,
          overdue: (inline) =>
              _MobileOverdue(workflow: workflow, inline: inline),
          row: (TaskItem task) => MobileTaskRow(
            key: ValueKey<String>(task.id),
            task: task,
            anchorDate: date,
            today: today,
            onOpenRelations: () =>
                showMobileTaskRelations(context, task, today),
            onSchedule: (TaskItem task) => unawaited(schedule.pickFor(task)),
            onUnschedule: (TaskItem task) =>
                unawaited(schedule.apply(task, null, null)),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object _, StackTrace _) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(selectedDayTasksProvider),
          child: const Text('无法读取任务，点此重试'),
        ),
      ),
    );
    return Column(
      children: <Widget>[
        Expanded(
          child: _DayBody(
            header: widget.header,
            controls: MobileDayControls(
              date: date,
              today: today,
              timelineEnabled: widget.timelineEnabled,
              showTimeline: _showTimeline,
              selectTimeline: (bool show) =>
                  setState(() => _showTimeline = show),
            ),
            child: content,
          ),
        ),
        MobileQuickDayEntry(
          compact: widget.compactEntry,
          key: ValueKey<String>(day),
          date: date,
          focusNode: _quickEntryFocus,
        ),
      ],
    );
  }
}

/// When the IME leaves only a few lines, scroll the calendar and controls
/// together. The separate entry field keeps its focus, selection and draft.
class _DayBody extends StatelessWidget {
  const _DayBody({required this.controls, required this.child, this.header});
  final Widget? header;
  final Widget controls;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final target = context.tokens.touchTargetMin;
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxWidth >= 10 * target;
        // Reserve space for wrapped controls, the toolbar and a portion of
        // the scrollable content. Keep both header and body mounted with IME.
        final minimum =
            target * (compact ? 3 : 4.5) + (header == null ? 0 : 3 * target);
        return SingleChildScrollView(
          primary: false,
          child: SizedBox(
            height: bounds.maxHeight.clamp(minimum, double.infinity),
            child: Column(
              children: [
                ?header,
                controls,
                Expanded(
                  child: AnimatedSwitcher(
                    duration: context.tokens.motionFast,
                    layoutBuilder: (current, previous) => Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final old in previous) IgnorePointer(child: old),
                        ?current,
                      ],
                    ),
                    child: child,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MobileOverdue extends ConsumerWidget {
  const _MobileOverdue({required this.workflow, required this.inline});
  final bool inline;

  final TaskWorkflowHelper workflow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool expanded =
        ref.watch(appSettingsStreamProvider).value?.mobileOverdueExpanded ??
        false;
    return OverdueCollapsibleBar(
      inline: inline,
      page: ref.watch(overdueDayPageProvider),
      expanded: expanded,
      onToggleExpanded: () => workflow.runAction(() async {
        await ref
            .read(settingsRepositoryProvider)
            .setMobileOverdueExpanded(!expanded);
      }),
      onLoadMore: ref.read(overdueExpansionStepsProvider.notifier).loadMore,
      onCompleteCatchUp: (TaskItem task) =>
          workflow.changeStatus(task, TaskStatus.done),
      onDeferToToday: (TaskItem task) => workflow.deferTask(
        task,
        Granularity.day.periodKeyForDate(workflow.today),
      ),
      onDeferPickDate: workflow.handleDeferPick,
      onCancelTask: (TaskItem task) =>
          workflow.changeStatus(task, TaskStatus.cancelled),
    );
  }
}
