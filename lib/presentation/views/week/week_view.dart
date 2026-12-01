import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/mini_calendar_popover.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/period_goal_strip.dart';
import '../../widgets/period_nav_bar.dart';
import '../../widgets/task_workflow_helper.dart';
import '../../widgets/workspace_navigation_helper.dart';
import 'week_day_column.dart';

/// Weekly workspace: top compact weekly goals strip + Monday–Sunday 7-column
/// day board.
class WeekView extends ConsumerWidget {
  const WeekView({super.key});

  static const double _minFullBoardWidth = 770.0;
  static const double _scrollableColumnWidth = 148.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
    final List<TaskItem> allTasks =
        ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];

    final String weekKey = PeriodKeyUtils.formatIsoWeekKey(selectedDate);
    final LocalDateRange weekRange =
        PeriodKeyUtils.tryParseIsoWeekRange(weekKey)!;
    final List<DateTime> days = List<DateTime>.generate(7, (int offset) {
      final DateTime utcDay = DateTime.utc(
        weekRange.start.year,
        weekRange.start.month,
        weekRange.start.day,
      ).add(Duration(days: offset));
      return DateTime(utcDay.year, utcDay.month, utcDay.day);
    });
    final Set<String> weekDayKeys =
        days.map(PeriodKeyUtils.formatDayKey).toSet();

    final List<TaskItem> weekGoals = _sortedMatches(
      allTasks.where(
        (TaskItem t) => t.granularity == Granularity.week && t.periodKey == weekKey,
      ),
    );
    final Map<String, List<TaskItem>> dayTasksByKey = <String, List<TaskItem>>{};
    for (final String key in weekDayKeys) {
      dayTasksByKey[key] = <TaskItem>[];
    }
    for (final TaskItem task in allTasks) {
      if (task.granularity == Granularity.day &&
          weekDayKeys.contains(task.periodKey)) {
        dayTasksByKey[task.periodKey]!.add(task);
      }
    }
    for (final MapEntry<String, List<TaskItem>> entry in dayTasksByKey.entries) {
      entry.value.sort(_compareTasks);
    }

    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: selectedDate,
      today: today,
    );

    void openTree(TaskItem task) {
      ref.read(relationDrawerTaskIdProvider.notifier).open(task.id);
    }

    final bool isViewingCurrentWeek =
        weekKey == PeriodKeyUtils.formatIsoWeekKey(today);
    final bool isCrossMonthWeek = days.first.month != days.last.month;
    final bool isCrossYearWeek = days.first.year != days.last.year;

    Widget buildColumn(int index) {
      final DateTime dayDate = days[index];
      final String dayKey = PeriodKeyUtils.formatDayKey(dayDate);
      final bool isMonthStart = isCrossMonthWeek && dayDate.day == 1;
      return WeekDayColumn(
        date: dayDate,
        dayKey: dayKey,
        isToday: dayDate == today,
        isSelected: dayDate == selectedDate,
        isPastDay: dayDate.isBefore(today),
        tasks: dayTasksByKey[dayKey] ?? const <TaskItem>[],
        isLastColumn: index == 6,
        monthBoundaryLabel: isMonthStart
            ? PeriodFormatters.formatMonthBoundaryLabel(
                dayDate,
                crossYear: isCrossYearWeek,
              )
            : null,
        emphasizeLeftBorder: isMonthStart,
        onOpenDay: () => openFinerWorkspace(
          context,
          ref,
          from: Granularity.week,
          detailGranularity: Granularity.day,
          anchorDate: dayDate,
        ),
        onQuickAdd: () => workflow.openCreateDialog(
          initialGranularity: Granularity.day,
          initialPeriodKey: dayKey,
        ),
        onToggleDone: (TaskItem task) =>
            workflow.runAction(() => actions.toggleDone(task)),
        onEdit: workflow.openEditDialog,
        onOpenTree: openTree,
        menuCallbacksBuilder: (TaskItem task) =>
            workflow.buildMenuCallbacks(task, onOpenTree: () => openTree(task)),
      );
    }

    return ColoredBox(
      color: tokens.bgSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PeriodNavBar(
            periodTitle: PeriodFormatters.formatWeekHeader(selectedDate),
            todayLabel: '本周',
            isViewingCurrentPeriod: isViewingCurrentWeek,
            onPrevious: () =>
                ref.read(selectedDateProvider.notifier).shiftWeeks(-1),
            onToday: () => ref.read(selectedDateProvider.notifier).goToToday(),
            onNext: () => ref.read(selectedDateProvider.notifier).shiftWeeks(1),
            onPickPeriod: () async {
              final DateTime? picked = await showMiniCalendarDialog(
                context,
                initialDate: selectedDate,
                today: today,
                title: '选择周所在日期',
              );
              if (picked != null) {
                ref.read(selectedDateProvider.notifier).selectDate(picked);
              }
            },
            onCreateTask: () => workflow.openCreateDialog(
              initialGranularity: Granularity.week,
              initialPeriodKey: weekKey,
            ),
          ),
          PeriodGoalStrip(
            title: isViewingCurrentWeek ? '本周目标' : '当周目标',
            addButtonLabel: '新增周目标',
            tasks: weekGoals,
            onAddGoal: () => workflow.openCreateDialog(
              initialGranularity: Granularity.week,
              initialPeriodKey: weekKey,
            ),
            onToggleDone: (TaskItem task) =>
                workflow.runAction(() => actions.toggleDone(task)),
            onEdit: workflow.openEditDialog,
            onOpenTree: openTree,
            onDelete: workflow.handleSafeDelete,
            menuCallbacksBuilder: (TaskItem task) => workflow.buildMenuCallbacks(
              task,
              onOpenTree: () => openTree(task),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext _, BoxConstraints constraints) {
                if (constraints.maxWidth >= _minFullBoardWidth) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List<Widget>.generate(
                      7,
                      (int index) => Expanded(child: buildColumn(index)),
                    ),
                  );
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    height: constraints.maxHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: List<Widget>.generate(
                        7,
                        (int index) => SizedBox(
                          width: _scrollableColumnWidth,
                          child: buildColumn(index),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static List<TaskItem> _sortedMatches(Iterable<TaskItem> source) {
    final List<TaskItem> list = source.toList()..sort(_compareTasks);
    return list;
  }

  static int _compareTasks(TaskItem a, TaskItem b) {
    final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    return a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
  }
}
