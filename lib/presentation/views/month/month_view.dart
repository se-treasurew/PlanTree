import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/app_settings.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/shell_navigation_provider.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/mini_calendar_popover.dart';
import '../../widgets/period_detail_dialog.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/period_goal_strip.dart';
import '../../widgets/period_nav_bar.dart';
import '../../widgets/task_workflow_helper.dart';
import 'month_calendar_cell.dart';

/// Monthly workspace: top monthly goals strip + classic 7-column calendar grid.
class MonthView extends ConsumerWidget {
  const MonthView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final List<TaskItem> allTasks =
        ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];

    final int displayYear = selectedDate.year;
    final int displayMonth = selectedDate.month;
    final String monthKey = PeriodKeyUtils.formatMonthKey(selectedDate);
    final List<DateTime> gridDates = _buildMonthGridDates(
      displayYear,
      displayMonth,
    );
    final Set<String> gridDayKeys =
        gridDates.map(PeriodKeyUtils.formatDayKey).toSet();

    final List<TaskItem> monthGoals = allTasks
        .where(
          (TaskItem t) =>
              t.granularity == Granularity.month && t.periodKey == monthKey,
        )
        .toList()
      ..sort(_compareTasks);

    final Map<String, List<TaskItem>> dayTasksByKey = <String, List<TaskItem>>{};
    for (final TaskItem task in allTasks) {
      if (task.granularity == Granularity.day &&
          gridDayKeys.contains(task.periodKey)) {
        dayTasksByKey.putIfAbsent(task.periodKey, () => <TaskItem>[]).add(task);
      }
    }
    for (final List<TaskItem> list in dayTasksByKey.values) {
      list.sort(_compareTasks);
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

    Future<void> openDay(DateTime date, String dayKey) async {
      ref.read(selectedDateProvider.notifier).selectDate(date);
      final Granularity? next =
          settings.resolveDrillDownGranularity(Granularity.month);
      if (next != null) {
        ref
            .read(shellNavigationProvider.notifier)
            .select(AppSection.fromGranularity(next));
      } else {
        await showPeriodDetailDialog(
          context,
          granularity: Granularity.day,
          periodKey: dayKey,
          anchorDate: date,
        );
      }
    }

    return ColoredBox(
      color: tokens.bgSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PeriodNavBar(
            periodTitle: PeriodFormatters.formatYearMonth(
              displayYear,
              displayMonth,
            ),
            todayLabel: '本月',
            onPrevious: () =>
                ref.read(selectedDateProvider.notifier).shiftMonths(-1),
            onToday: () => ref.read(selectedDateProvider.notifier).goToToday(),
            onNext: () =>
                ref.read(selectedDateProvider.notifier).shiftMonths(1),
            onPickPeriod: () async {
              final DateTime? picked = await showMiniCalendarDialog(
                context,
                initialDate: selectedDate,
                today: today,
                title: '选择月份所在日期',
              );
              if (picked != null) {
                ref.read(selectedDateProvider.notifier).selectDate(picked);
              }
            },
            onCreateTask: () => workflow.openCreateDialog(
              initialGranularity: Granularity.month,
              initialPeriodKey: monthKey,
            ),
          ),
          PeriodGoalStrip(
            title: '本月目标',
            addButtonLabel: '新增月目标',
            tasks: monthGoals,
            onAddGoal: () => workflow.openCreateDialog(
              initialGranularity: Granularity.month,
              initialPeriodKey: monthKey,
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
          Container(
            height: 28,
            decoration: BoxDecoration(
              color: tokens.bgCanvas,
              border: Border(
                bottom: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
            ),
            child: Row(
              children: PeriodFormatters.weekdayShortLabels
                  .map(
                    (String label) => Expanded(
                      child: Center(
                        child: Text(
                          '周$label',
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Expanded(
            child: Column(
              children: List<Widget>.generate(6, (int row) {
                return Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List<Widget>.generate(7, (int col) {
                      final DateTime cellDate = gridDates[(row * 7) + col];
                      final String dayKey = PeriodKeyUtils.formatDayKey(cellDate);
                      return Expanded(
                        child: MonthCalendarCell(
                          date: cellDate,
                          dayKey: dayKey,
                          inMonth: cellDate.month == displayMonth,
                          isToday: cellDate == today,
                          isSelected: cellDate == selectedDate,
                          isPastDay: cellDate.isBefore(today),
                          isLastColumn: col == 6,
                          isLastRow: row == 5,
                          tasks: dayTasksByKey[dayKey] ?? const <TaskItem>[],
                          onTapCell: () => openDay(cellDate, dayKey),
                          onQuickAdd: () => workflow.openCreateDialog(
                            initialGranularity: Granularity.day,
                            initialPeriodKey: dayKey,
                          ),
                          onTapTask: workflow.openEditDialog,
                          menuCallbacksBuilder: (TaskItem task) =>
                              workflow.buildMenuCallbacks(
                            task,
                            onOpenTree: () => openTree(task),
                          ),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  static List<DateTime> _buildMonthGridDates(int year, int month) {
    final DateTime firstUtc = DateTime.utc(year, month, 1);
    final int leading = firstUtc.weekday - DateTime.monday;
    final DateTime startUtc = firstUtc.subtract(Duration(days: leading));
    return List<DateTime>.generate(42, (int index) {
      final DateTime d = startUtc.add(Duration(days: index));
      return DateTime(d.year, d.month, d.day);
    });
  }

  static int _compareTasks(TaskItem a, TaskItem b) {
    final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    return a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
  }
}
