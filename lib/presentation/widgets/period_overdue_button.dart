import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../providers/day_view_providers.dart';
import 'linear_surface_button.dart';
import 'overdue_task_row.dart';
import 'period_formatters.dart';
import 'task_workflow_helper.dart';

enum _Action { complete, current, pick, cancel }

typedef _Selection = (TaskItem, _Action);

/// Keep older goals accessible even when the displayed period is empty.
/// The modal is bounded so a backlog never pushes the calendar off screen.
class PeriodOverdueButton extends ConsumerWidget {
  const PeriodOverdueButton({
    super.key,
    required this.granularity,
    this.mobile = false,
  });

  final Granularity granularity;
  final bool mobile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(overdueGoalsProvider(granularity)).length;
    if (count == 0) return const SizedBox.shrink();
    return LinearSurfaceButton(
      key: ValueKey('overdue_goals_${granularity.name}'),
      label: '逾期 $count',
      tooltip: '查看全部逾期${granularity.label}任务',
      compact: true,
      touchTarget: mobile,
      isDanger: true,
      onTap: () => _choose(context, ref),
    );
  }

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final selected = await showDialog<_Selection>(
      context: context,
      builder: (_) => _OverdueGoalsDialog(scale: granularity, mobile: mobile),
    );
    if (selected == null || !context.mounted) return;
    final (task, action) = selected;
    final today = ref.read(localCalendarDayProvider);
    final workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      today: today,
      anchorDate: ref.read(selectedDateProvider),
      fullScreenEditor: mobile,
    );
    switch (action) {
      case _Action.complete:
        await workflow.changeStatus(task, TaskStatus.done);
      case _Action.current:
        await workflow.deferTask(task, granularity.periodKeyForDate(today));
      case _Action.pick:
        await workflow.handleDeferPick(task);
      case _Action.cancel:
        await workflow.changeStatus(task, TaskStatus.cancelled);
    }
  }
}

class _OverdueGoalsDialog extends ConsumerWidget {
  const _OverdueGoalsDialog({required this.scale, required this.mobile});

  final Granularity scale;
  final bool mobile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(overdueGoalsProvider(scale));
    final tokens = context.tokens;
    final type = Theme.of(context).textTheme;
    return Dialog(
      elevation: 0,
      insetPadding: EdgeInsets.all(mobile ? tokens.space2 : tokens.space4),
      backgroundColor: tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(width: tokens.borderWidth, color: tokens.borderSubtle),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 540),
        child: Padding(
          padding: EdgeInsets.all(tokens.space3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '逾期${scale.label}任务 (${tasks.length})',
                      style: AppTheme.tabular(type.titleLarge!),
                    ),
                  ),
                  LinearSurfaceButton(
                    icon: Icons.close,
                    tooltip: '关闭',
                    compact: true,
                    touchTarget: mobile,
                    onTap: () => Navigator.pop(context),
                  ),
                ],
              ),
              if (tasks.isEmpty) const Text('没有逾期任务'),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: tasks.length,
                  itemBuilder: (context, index) {
                    final task = tasks[index];
                    void choose(_Action action) =>
                        Navigator.pop(context, (task, action));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (index == 0 ||
                            task.periodKey != tasks[index - 1].periodKey)
                          Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: tokens.space2,
                            ),
                            child: Text(
                              PeriodFormatters.formatWeekRangeTooltip(
                                    scale,
                                    task.periodKey,
                                  ) ??
                                  task.periodKey,
                              style: AppTheme.tabular(type.titleSmall!),
                            ),
                          ),
                        OverdueTaskRow(
                          task: task,
                          onCompleteCatchUp: () => choose(_Action.complete),
                          onDeferToToday: () => choose(_Action.current),
                          onDeferPickDate: () => choose(_Action.pick),
                          onCancelTask: () => choose(_Action.cancel),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
