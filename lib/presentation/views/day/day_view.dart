import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/overdue_day_page.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../../domain/services/day_pane_layout_service.dart';
import '../../../domain/services/timeline_layout_service.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/mini_calendar_popover.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/period_nav_bar.dart';
import '../../widgets/resizable_pane_divider.dart';
import '../../widgets/task_workflow_helper.dart';
import 'day_reference_sidebar.dart';
import 'day_task_pane.dart';
import 'day_timeline_pane.dart';

/// Day View assembling unified date navigation and three resizable panes:
/// collapsible upper reference sidebar (left), task list + overdue bar (center),
/// and optional `00:00–24:00` timeline (right).
class DayView extends ConsumerWidget {
  const DayView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime localNow = ref.watch(localClockProvider)();
    final DateTime today = PeriodKeyUtils.dateOnly(localNow);
    final bool isCollapsed = ref.watch(dayReferenceCollapsedProvider);
    final Set<Granularity> collapsedUpperSections =
        ref.watch(dayReferenceCollapsedSectionsProvider);
    final bool timelineEnabled = ref.watch(dayTimelineEnabledProvider);
    final bool timelineZoomPanEnabled =
        ref.watch(dayTimelineZoomPanEnabledProvider);
    final int timelineDragLockThreshold =
        ref.watch(dayTimelineDragLockThresholdProvider);
    final DayPaneLayoutPrefs panePrefs = ref.watch(dayPaneLayoutProvider);
    final DayPaneLayoutService paneLayout =
        ref.watch(dayPaneLayoutServiceProvider);
    final List<UpperReferenceSection> upperSections =
        ref.watch(dayUpperReferenceSectionsProvider);
    final List<TaskItem> allDayTasks =
        ref.watch(selectedDayTasksProvider).value ?? const <TaskItem>[];
    final List<TaskItem> scheduledTasks =
        ref.watch(selectedDayScheduledTasksProvider);
    final Map<String, TaskItem> tasksById = ref.watch(liveTasksByIdProvider);
    final int focusSignal = ref.watch(quickAddFocusSignalProvider);
    final OverdueDayPage overduePage = ref.watch(overdueDayPageProvider);
    final bool overdueExpanded = ref.watch(overdueExpandedProvider);
    final TimelineLayoutService timelineLayout =
        ref.watch(timelineLayoutServiceProvider);
    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context, ref: ref, anchorDate: selectedDate, today: today,
    );
    final String todayKey = PeriodKeyUtils.formatDayKey(today);
    final String selectedDayKey = PeriodKeyUtils.formatDayKey(selectedDate);
    void openTree(TaskItem t) => ref.read(relationDrawerTaskIdProvider.notifier).open(t.id);
    void deferNext(TaskItem t) => workflow.runAction(() => actions.deferTask(t.id, t.granularity.shiftPeriodKey(t.periodKey, 1)));
    void copyNext(TaskItem t) {
      final String next = t.granularity.shiftPeriodKey(t.periodKey, 1);
      workflow.runAction(() => actions.copyTaskToPeriod(t.id, next), successMessage: '已复制至 $next');
    }
    void changeStatus(TaskItem t, TaskStatus s) => workflow.runAction(() => actions.setStatus(t.id, s));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PeriodNavBar(
          periodTitle: PeriodFormatters.formatDayHeader(selectedDate),
          todayLabel: '今天',
          isViewingCurrentPeriod: selectedDate == today,
          showSidebarToggle: true,
          isSidebarCollapsed: isCollapsed,
          onToggleSidebar: () => ref.read(dayReferenceCollapsedProvider.notifier).toggle(),
          onPrevious: () => ref.read(selectedDateProvider.notifier).shiftDays(-1),
          onToday: () => ref.read(selectedDateProvider.notifier).goToToday(),
          onNext: () => ref.read(selectedDateProvider.notifier).shiftDays(1),
          onPickPeriod: () async {
            final DateTime? picked = await showMiniCalendarDialog(
              context, initialDate: selectedDate, today: today, title: '选择日期',
            );
            if (picked != null) ref.read(selectedDateProvider.notifier).selectDate(picked);
          },
          trailingActions: <Widget>[
            LinearSurfaceButton(
              key: const ValueKey<String>('toggle_day_timeline'),
              icon: Icons.view_timeline_outlined,
              label: '时间轴',
              compact: true,
              isActive: timelineEnabled,
              tooltip: timelineEnabled ? '隐藏右侧时间轴' : '显示右侧时间轴',
              onTap: () => workflow.runAction(() => actions.setDayTimelineEnabled(!timelineEnabled)),
            ),
          ],
          onCreateTask: workflow.openCreateDialog,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (BuildContext _, BoxConstraints constraints) {
              final double totalWidth = constraints.maxWidth;
              final DayPaneComputedWidths widths = paneLayout.computeWidths(
                totalWidth: totalWidth,
                showSidebar: !isCollapsed,
                showTimeline: timelineEnabled,
                prefs: panePrefs,
                dividerWidth: ResizablePaneDivider.layoutWidth,
              );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (!isCollapsed) ...<Widget>[
                    DayReferenceSidebar(
                      width: widths.sidebarWidth,
                      showRightBorder: false,
                      today: today,
                      sections: upperSections,
                      collapsedGranularities: collapsedUpperSections,
                      onToggleSection: (Granularity g) => ref.read(dayReferenceCollapsedSectionsProvider.notifier).toggle(g),
                      onExpandSection: (Granularity g) => ref.read(dayReferenceCollapsedSectionsProvider.notifier).expand(g),
                      onCreateUpperTask: (Granularity g, String key) => workflow.openCreateDialog(initialGranularity: g, initialPeriodKey: key),
                      onEditUpperTask: workflow.openEditDialog,
                      onToggleDone: (TaskItem t) => workflow.runAction(() => actions.toggleDone(t)),
                      onDeleteUpperTask: workflow.handleSafeDelete,
                      onDeferNext: deferNext,
                      onDeferPick: workflow.handleDeferPick,
                      onCopyNext: copyNext,
                      onCopyPick: workflow.handleCopyPick,
                      onChangeStatus: changeStatus,
                      onAttachChild: (TaskItem child, TaskItem parent) => workflow.runAction(
                        () => actions.reparentTask(
                          child.id,
                          parent.id,
                          expectedParentId: child.parentId,
                        ),
                        successMessage: '已关联至「${parent.title}」',
                      ),
                      onOpenTree: openTree,
                    ),
                    ResizablePaneDivider(
                      key: const ValueKey<String>('day_sidebar_divider'),
                      tooltip: '拖动调整参考栏宽度 · 双击恢复默认',
                      onDragDelta: (double dx) => ref.read(dayPaneLayoutProvider.notifier).resizeSidebar(
                        totalWidth: totalWidth, showTimeline: timelineEnabled, deltaX: dx,
                      ),
                      onReset: () => ref.read(dayPaneLayoutProvider.notifier).resetSidebar(),
                    ),
                  ],
                  SizedBox(
                    width: widths.centerWidth,
                    child: DayTaskPane(
                      dayTasks: allDayTasks,
                      tasksById: tasksById,
                      isSelectedDayPast: selectedDate.isBefore(today),
                      focusSignal: focusSignal,
                      overduePage: overduePage,
                      overdueExpanded: overdueExpanded,
                      timelineEnabled: timelineEnabled,
                      onQuickCreate: (String title) => workflow.runAction(() => actions.quickCreateDayTask(title, selectedDate)),
                      onToggleDone: (TaskItem t) => workflow.runAction(() => actions.toggleDone(t)),
                      onEditTask: workflow.openEditDialog,
                      onDeferNext: deferNext,
                      onDeferPick: workflow.handleDeferPick,
                      onCopyNext: copyNext,
                      onCopyPick: workflow.handleCopyPick,
                      onChangeStatus: changeStatus,
                      onDeleteTask: workflow.handleSafeDelete,
                      onOpenTree: openTree,
                      onUnscheduleTask: workflow.unscheduleTaskWithUndo,
                      onToggleOverdueExpanded: () => ref.read(overdueExpandedProvider.notifier).toggle(),
                      onLoadMoreOverdue: () => ref.read(overdueExpansionStepsProvider.notifier).loadMore(),
                      onOverdueCatchUp: (TaskItem t) => workflow.runAction(() => actions.setStatus(t.id, TaskStatus.done), successMessage: '已补签完成'),
                      onOverdueDeferToday: (TaskItem t) => workflow.runAction(() => actions.deferTask(t.id, todayKey), successMessage: '已顺延至今天'),
                      onOverdueDeferPick: workflow.handleDeferPick,
                      onOverdueCancel: (TaskItem t) => workflow.runAction(() => actions.setStatus(t.id, TaskStatus.cancelled)),
                    ),
                  ),
                  if (timelineEnabled) ...<Widget>[
                    ResizablePaneDivider(
                      key: const ValueKey<String>('day_timeline_divider'),
                      tooltip: '拖动调整清单与时间轴比例 · 双击恢复均分',
                      onDragDelta: (double dx) => ref.read(dayPaneLayoutProvider.notifier).resizeTimelineSplit(
                        totalWidth: totalWidth, showSidebar: !isCollapsed, deltaX: dx,
                      ),
                      onReset: () => ref.read(dayPaneLayoutProvider.notifier).resetTimelineSplit(),
                    ),
                    SizedBox(
                      width: widths.timelineWidth,
                      child: DayTimelinePane(
                        showLeftBorder: false,
                        scheduledTasks: scheduledTasks,
                        layoutService: timelineLayout,
                        isToday: selectedDate == today,
                        localNow: localNow,
                        zoomPanEnabled: timelineZoomPanEnabled,
                        dragLockThresholdPercent: timelineDragLockThreshold,
                        onScheduleTask: (TaskItem task, int start, int end) => workflow.scheduleTaskWithUndo(task, start, end),
                        onCreateScheduledSlot: (int start, int end) => workflow.openCreateDialog(
                          initialGranularity: Granularity.day, initialPeriodKey: selectedDayKey,
                          initialStartMinute: start, initialEndMinute: end,
                        ),
                        onEditTask: workflow.openEditDialog,
                        onToggleDone: (TaskItem t) => workflow.runAction(() => actions.toggleDone(t)),
                        onOpenTree: openTree,
                        onUnscheduleTask: workflow.unscheduleTaskWithUndo,
                        onDeferNext: deferNext,
                        onDeferPick: workflow.handleDeferPick,
                        onCopyNext: copyNext,
                        onCopyPick: workflow.handleCopyPick,
                        onChangeStatus: changeStatus,
                        onDeleteTask: workflow.handleSafeDelete,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
