import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/overdue_day_page.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/repository_providers.dart';
import '../../widgets/mini_calendar_popover.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/period_nav_bar.dart';
import '../../widgets/task_workflow_helper.dart';
import 'day_reference_sidebar.dart';
import 'day_task_pane.dart';

/// Slice 3 Day View assembling unified date navigation, collapsible upper
/// reference sidebar (left), and quick-add + list + overdue bar (center).
class DayView extends ConsumerWidget {
  const DayView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
    final bool isCollapsed = ref.watch(dayReferenceCollapsedProvider);
    final List<UpperReferenceSection> upperSections =
        ref.watch(dayUpperReferenceSectionsProvider);
    final List<TaskItem> dayTasks =
        ref.watch(selectedDayTasksProvider).value ?? const <TaskItem>[];
    final Map<String, TaskItem> tasksById = ref.watch(liveTasksByIdProvider);
    final int focusSignal = ref.watch(quickAddFocusSignalProvider);
    final OverdueDayPage overduePage = ref.watch(overdueDayPageProvider);
    final bool overdueExpanded = ref.watch(overdueExpandedProvider);
    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: selectedDate,
      today: today,
    );
    final String todayKey = PeriodKeyUtils.formatDayKey(today);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PeriodNavBar(
          periodTitle: PeriodFormatters.formatDayHeader(selectedDate),
          todayLabel: '今天',
          subtitleBadge: selectedDate == today ? '今日' : null,
          showSidebarToggle: true,
          isSidebarCollapsed: isCollapsed,
          onToggleSidebar: () =>
              ref.read(dayReferenceCollapsedProvider.notifier).toggle(),
          onPrevious: () =>
              ref.read(selectedDateProvider.notifier).shiftDays(-1),
          onToday: () => ref.read(selectedDateProvider.notifier).goToToday(),
          onNext: () => ref.read(selectedDateProvider.notifier).shiftDays(1),
          onPickPeriod: () async {
            final DateTime? picked = await showMiniCalendarDialog(
              context,
              initialDate: selectedDate,
              today: today,
              title: '选择日期',
            );
            if (picked != null) {
              ref.read(selectedDateProvider.notifier).selectDate(picked);
            }
          },
          onCreateTask: workflow.openCreateDialog,
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!isCollapsed)
                DayReferenceSidebar(
                  sections: upperSections,
                  onCreateUpperTask: (Granularity g, String key) =>
                      workflow.openCreateDialog(
                    initialGranularity: g,
                    initialPeriodKey: key,
                  ),
                  onEditUpperTask: workflow.openEditDialog,
                  onToggleDone: (TaskItem t) =>
                      workflow.runAction(() => actions.toggleDone(t)),
                  onDeleteUpperTask: workflow.handleSafeDelete,
                  onAttachChild: (TaskItem child, TaskItem parent) =>
                      workflow.runAction(
                    () => actions.reparentTask(child.id, parent.id),
                    successMessage: '已关联至「${parent.title}」',
                  ),
                ),
              Expanded(
                child: DayTaskPane(
                  dayTasks: dayTasks,
                  tasksById: tasksById,
                  isSelectedDayPast: selectedDate.isBefore(today),
                  focusSignal: focusSignal,
                  overduePage: overduePage,
                  overdueExpanded: overdueExpanded,
                  onQuickCreate: (String title) => workflow.runAction(
                    () => actions.quickCreateDayTask(title, selectedDate),
                  ),
                  onToggleDone: (TaskItem t) =>
                      workflow.runAction(() => actions.toggleDone(t)),
                  onEditTask: workflow.openEditDialog,
                  onDeferNext: (TaskItem t) => workflow.runAction(
                    () => actions.deferTask(
                      t.id,
                      t.granularity.shiftPeriodKey(t.periodKey, 1),
                    ),
                  ),
                  onDeferPick: workflow.handleDeferPick,
                  onCopyNext: (TaskItem t) {
                    final String next =
                        t.granularity.shiftPeriodKey(t.periodKey, 1);
                    workflow.runAction(
                      () => actions.copyTaskToPeriod(t.id, next),
                      successMessage: '已复制至 $next',
                    );
                  },
                  onCopyPick: workflow.handleCopyPick,
                  onChangeStatus: (TaskItem t, TaskStatus status) =>
                      workflow.runAction(() => actions.setStatus(t.id, status)),
                  onDeleteTask: workflow.handleSafeDelete,
                  onToggleOverdueExpanded: () =>
                      ref.read(overdueExpandedProvider.notifier).toggle(),
                  onLoadMoreOverdue: () => ref
                      .read(overdueExpansionStepsProvider.notifier)
                      .loadMore(),
                  onOverdueCatchUp: (TaskItem t) => workflow.runAction(
                    () => actions.setStatus(t.id, TaskStatus.done),
                    successMessage: '已补签完成',
                  ),
                  onOverdueDeferToday: (TaskItem t) => workflow.runAction(
                    () => actions.deferTask(t.id, todayKey),
                    successMessage: '已顺延至今天',
                  ),
                  onOverdueDeferPick: workflow.handleDeferPick,
                  onOverdueCancel: (TaskItem t) => workflow.runAction(
                    () => actions.setStatus(t.id, TaskStatus.cancelled),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
