import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/plan_batch.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/services/planning_branch_service.dart';
import '../../../domain/services/planning_parent_service.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_dialog.dart';
import 'planning_parent_dialog.dart';

class PlanningChildChoice extends StatelessWidget {
  const PlanningChildChoice({
    super.key,
    required this.task,
    required this.impact,
    required this.action,
    required this.preview,
    required this.decision,
    required this.onChanged,
  });

  final TaskItem task;
  final BranchImpact impact;
  final PlanAction action;
  final BranchPreview preview;
  final ChildDecision? decision;
  final ValueChanged<ChildDecision?> onChanged;

  Future<void> _choose(BuildContext context) async {
    final t = context.tokens;
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => PlanningDialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(task.title, style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: t.space1),
            Text(
              task.periodKey,
              style: AppTheme.tabular(Theme.of(context).textTheme.bodySmall!),
            ),
            SizedBox(height: t.space3),
            for (final option in [
              '保持不变',
              if (action.changesPeriod) '选择新周期',
              if (action == PlanAction.complete) '标记完成',
              if (!action.changesPeriod) '取消任务',
              if (action == PlanAction.complete || action == PlanAction.archive)
                '更换上级',
            ])
              Padding(
                padding: EdgeInsets.only(bottom: t.space2),
                child: LinearSurfaceButton(
                  label: option,
                  touchTarget: true,
                  onTap: () => Navigator.pop(dialog, option),
                ),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted || result == null) return;
    switch (result) {
      case '保持不变':
        onChanged(null);
      case '标记完成':
        onChanged(const ChildDecision.complete());
      case '取消任务':
        onChanged(const ChildDecision.cancel());
      case '选择新周期':
        final period = await showTargetPeriodPickerDialog(
          context,
          granularity: task.granularity,
          initialPeriodKey: task.periodKey,
          today: impact.data.today,
          title: '调整下级周期',
        );
        if (context.mounted && period != null) {
          onChanged(
            period == task.periodKey ? null : ChildDecision.reschedule(period),
          );
        }
      case '更换上级':
        final target = await choosePlanningParent(
          context,
          impact.data,
          current: task.parent,
          scale: task.granularity,
          period: task.periodKey,
          childId: task.id,
          excluded: {
            impact.root,
            for (final item in impact.descendants) TaskParent.task(item.id),
          },
        );
        if (target == null || !context.mounted) return;
        if (await confirmParentPeriod(
              context,
              impact.data,
              target,
              task.granularity,
              task.periodKey,
            ) &&
            context.mounted) {
          onChanged(ChildDecision.move(target));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final overdue = const TaskLifecycleService().isOverdue(
      task,
      impact.data.today,
    );
    final label = switch (decision?.action) {
      ChildAction.complete => '完成',
      ChildAction.cancel => '取消任务',
      ChildAction.move =>
        '移至 ${const PlanningParentService().title(impact.data, decision!.parent!)}',
      ChildAction.reschedule => '改至 ${decision!.period}',
      null => preview.followsParent.contains(task.id) ? '随上级移出' : '保留',
    };
    final path = impact.data.pathFor(task);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: t.space2),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: LinearSurfaceButton(
                    key: ValueKey('decide-${task.id}'),
                    label: label,
                    compact: true,
                    icon: Icons.expand_more,
                    isActive: decision != null,
                    touchTarget: MediaQuery.sizeOf(context).width < 960,
                    onTap: () => _choose(context),
                  ),
                ),
              ),
            ],
          ),
          Text(
            [
              task.periodKey,
              if (preview.crossPeriod.contains(task.id)) '与上级跨期',
              if (overdue) '逾期',
              if (task.isScheduled) '已排期',
              if (task.hasReminder) '有提醒',
              if (path.length > 1) '上级 · ${path.last}',
            ].join(' · '),
            style: AppTheme.tabular(
              style.bodySmall!.copyWith(
                color: overdue ? t.semanticOverdue : t.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
