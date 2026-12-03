import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../providers/day_view_providers.dart';
import '../widgets/overdue_collapsible_bar.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_day_controls.dart';
import 'mobile_day_list.dart';
import 'mobile_day_schedule_actions.dart';
import 'mobile_day_timeline.dart';
import 'mobile_goal_tree.dart';
import 'mobile_quick_day_entry.dart';
import 'mobile_task_row.dart';

class MobileDayView extends ConsumerStatefulWidget {
  const MobileDayView({
    super.key,
    required this.date,
    required this.now,
    required this.timelineEnabled,
    required this.keyboardVisible,
    this.header,
  });

  final DateTime date;
  final DateTime now;
  final bool timelineEnabled;
  final bool keyboardVisible;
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
    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
      fullScreenEditor: true,
    );
    final MobileDayScheduleActions schedule = MobileDayScheduleActions(
      workflow,
      actions,
    );
    final AsyncValue<List<TaskItem>> tasks = ref.watch(
      selectedDayTasksProvider,
    );
    final Widget content = tasks.when(
      data: (List<TaskItem> all) {
        final List<TaskItem> scheduled =
            all.where((TaskItem task) => task.isScheduled).toList()..sort(
              (TaskItem a, TaskItem b) =>
                  a.startMinute!.compareTo(b.startMinute!),
            );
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
          all: all,
          scheduled: scheduled,
          groupSchedule: widget.timelineEnabled,
          overdue: _MobileOverdue(workflow: workflow, actions: actions),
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
    final AppTokens tokens = context.tokens;
    return Column(
      children: <Widget>[
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) =>
                SingleChildScrollView(
                  primary: false,
                  child: ConstrainedBox(
                    constraints: BoxConstraints.tightFor(
                      height: constraints.maxHeight.clamp(
                        280.0,
                        double.infinity,
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        ?widget.header,
                        MobileDayControls(
                          date: date,
                          today: today,
                          timelineEnabled: widget.timelineEnabled,
                          showTimeline: _showTimeline,
                          selectTimeline: (bool show) =>
                              setState(() => _showTimeline = show),
                        ),
                        Expanded(
                          child: AnimatedSwitcher(
                            duration: tokens.motionFast,
                            layoutBuilder:
                                (
                                  Widget? currentChild,
                                  List<Widget> previousChildren,
                                ) => Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    ...previousChildren.map(
                                      (Widget child) =>
                                          IgnorePointer(child: child),
                                    ),
                                    ?currentChild,
                                  ],
                                ),
                            transitionBuilder:
                                (Widget child, Animation<double> animation) =>
                                    AnimatedBuilder(
                                      animation: animation,
                                      builder:
                                          (
                                            BuildContext context,
                                            Widget? inner,
                                          ) {
                                            final double t = Curves.easeOutCubic
                                                .transform(animation.value);
                                            return Opacity(
                                              opacity: t,
                                              child: Transform.translate(
                                                offset: Offset(0, 8 * (1 - t)),
                                                child: inner,
                                              ),
                                            );
                                          },
                                      child: child,
                                    ),
                            child: content,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ),
        ),
        MobileQuickDayEntry(
          key: ValueKey<String>(day),
          date: date,
          focusNode: _quickEntryFocus,
        ),
      ],
    );
  }
}

class _MobileOverdue extends ConsumerWidget {
  const _MobileOverdue({required this.workflow, required this.actions});

  final TaskWorkflowHelper workflow;
  final TaskActionsController actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) => OverdueCollapsibleBar(
    page: ref.watch(overdueDayPageProvider),
    expanded: ref.watch(overdueExpandedProvider),
    onToggleExpanded: ref.read(overdueExpandedProvider.notifier).toggle,
    onLoadMore: ref.read(overdueExpansionStepsProvider.notifier).loadMore,
    onCompleteCatchUp: (TaskItem task) =>
        workflow.runAction(() => actions.setStatus(task.id, TaskStatus.done)),
    onDeferToToday: (TaskItem task) => workflow.runAction(
      () => actions.deferTask(
        task.id,
        Granularity.day.periodKeyForDate(workflow.today),
      ),
    ),
    onDeferPickDate: workflow.handleDeferPick,
    onCancelTask: (TaskItem task) => workflow.runAction(
      () => actions.setStatus(task.id, TaskStatus.cancelled),
    ),
  );
}
