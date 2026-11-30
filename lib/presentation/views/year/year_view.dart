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
import 'year_month_card.dart';

/// Yearly workspace: top annual goals strip + responsive 4×3 twelve-month card
/// grid displaying each month's `MONTH` tasks.
class YearView extends ConsumerWidget {
  const YearView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final List<TaskItem> allTasks =
        ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];

    final int year = selectedDate.year;
    final String yearKey = PeriodKeyUtils.formatYearKey(selectedDate);
    final String currentMonthKey = PeriodKeyUtils.formatMonthKey(today);

    final List<TaskItem> yearGoals = allTasks
        .where(
          (TaskItem t) =>
              t.granularity == Granularity.year && t.periodKey == yearKey,
        )
        .toList()
      ..sort(_compareTasks);

    final Map<String, List<TaskItem>> monthTasksByKey =
        <String, List<TaskItem>>{};
    for (final TaskItem task in allTasks) {
      if (task.granularity == Granularity.month &&
          task.periodKey.startsWith('$yearKey-')) {
        monthTasksByKey
            .putIfAbsent(task.periodKey, () => <TaskItem>[])
            .add(task);
      }
    }
    for (final List<TaskItem> list in monthTasksByKey.values) {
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

    Future<void> openMonth(int month, String monthKey) async {
      final DateTime anchor = DateTime(year, month, 1);
      ref.read(selectedDateProvider.notifier).selectDate(anchor);
      final Granularity? next =
          settings.resolveDrillDownGranularity(Granularity.year);
      if (next != null) {
        ref
            .read(shellNavigationProvider.notifier)
            .select(AppSection.fromGranularity(next));
      } else {
        await showPeriodDetailDialog(
          context,
          granularity: Granularity.month,
          periodKey: monthKey,
          anchorDate: anchor,
        );
      }
    }

    return ColoredBox(
      color: tokens.bgSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PeriodNavBar(
            periodTitle: PeriodFormatters.formatYearHeader(selectedDate),
            todayLabel: '今年',
            onPrevious: () =>
                ref.read(selectedDateProvider.notifier).shiftYears(-1),
            onToday: () => ref.read(selectedDateProvider.notifier).goToToday(),
            onNext: () => ref.read(selectedDateProvider.notifier).shiftYears(1),
            onPickPeriod: () async {
              final DateTime? picked = await showMiniCalendarDialog(
                context,
                initialDate: selectedDate,
                today: today,
                title: '选择年份所在日期',
              );
              if (picked != null) {
                ref.read(selectedDateProvider.notifier).selectDate(picked);
              }
            },
            onCreateTask: () => workflow.openCreateDialog(
              initialGranularity: Granularity.year,
              initialPeriodKey: yearKey,
            ),
          ),
          PeriodGoalStrip(
            title: '年度目标',
            addButtonLabel: '新增年目标',
            tasks: yearGoals,
            onAddGoal: () => workflow.openCreateDialog(
              initialGranularity: Granularity.year,
              initialPeriodKey: yearKey,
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
                final int columns = constraints.maxWidth >= 960
                    ? 4
                    : (constraints.maxWidth >= 660 ? 3 : 2);
                return GridView.builder(
                  padding: EdgeInsets.all(tokens.space4),
                  itemCount: 12,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: tokens.space3,
                    mainAxisSpacing: tokens.space3,
                    mainAxisExtent: 152,
                  ),
                  itemBuilder: (BuildContext _, int index) {
                    final int month = index + 1;
                    final String monthKey =
                        PeriodKeyUtils.formatMonthKey(DateTime(year, month, 1));
                    return YearMonthCard(
                      month: month,
                      monthKey: monthKey,
                      isCurrentMonth: monthKey == currentMonthKey,
                      tasks: monthTasksByKey[monthKey] ?? const <TaskItem>[],
                      onOpenMonth: () => openMonth(month, monthKey),
                      onQuickAdd: () => workflow.openCreateDialog(
                        initialGranularity: Granularity.month,
                        initialPeriodKey: monthKey,
                      ),
                      onToggleDone: (TaskItem task) =>
                          workflow.runAction(() => actions.toggleDone(task)),
                      onEdit: workflow.openEditDialog,
                      onOpenTree: openTree,
                      menuCallbacksBuilder: (TaskItem task) =>
                          workflow.buildMenuCallbacks(
                        task,
                        onOpenTree: () => openTree(task),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static int _compareTasks(TaskItem a, TaskItem b) {
    final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    return a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
  }
}
