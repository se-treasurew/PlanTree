import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_goal_tree.dart';
import 'mobile_task_row.dart';

class MobilePeriodDetails extends ConsumerWidget {
  const MobilePeriodDetails({
    super.key,
    required this.granularity,
    required this.anchor,
    required this.today,
  });

  final Granularity granularity;
  final DateTime anchor;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final String period = granularity.periodKeyForDate(anchor);
    final List<TaskItem> tasks =
        (ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[])
            .where(
              (TaskItem task) =>
                  task.granularity == granularity && task.periodKey == period,
            )
            .toList();
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: anchor,
      today: today,
      fullScreenEditor: true,
    );
    return Dialog(
      insetPadding: EdgeInsets.all(tokens.space3),
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.all(tokens.space3),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    PeriodFormatters.formatPeriodBadge(granularity, period),
                    style: AppTheme.tabular(
                      Theme.of(context).textTheme.titleLarge!,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => workflow.openCreateDialog(
                    initialGranularity: granularity,
                    initialPeriodKey: period,
                  ),
                  color: tokens.accentPrimary,
                  tooltip: '新建任务',
                  icon: const Icon(Icons.add),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  color: tokens.textSecondary,
                  tooltip: '关闭周期详情',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (tasks.isEmpty) const Text('当前周期暂无任务'),
            for (final TaskItem task in tasks)
              MobileTaskRow(
                task: task,
                anchorDate: anchor,
                today: today,
                onOpenRelations: () =>
                    showMobileTaskRelations(context, task, today),
              ),
          ],
        ),
      ),
    );
  }
}
