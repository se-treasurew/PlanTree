import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/services/planning_filter_service.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

Future<void> chooseTreeFilter(
  BuildContext context,
  WorkspaceTreeController c,
) async {
  final t = context.tokens;
  final choice = await showDialog<PlanningFilter>(
    context: context,
    builder: (dialog) => PlanningDialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('筛选当前任务', style: Theme.of(context).textTheme.titleMedium),
          SizedBox(height: t.space2),
          Text(
            c.tasksOnly
                ? '筛选时保留上级路径，数量只统计匹配的任务。'
                : c.timeLanes
                ? '在当前时间范围内筛选。仅统计匹配任务，隐藏历史安排。'
                : '筛选时保留上级路径，隐藏历史安排。数量只统计匹配的任务。',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textSecondary),
          ),
          SizedBox(height: t.space3),
          for (final f in PlanningFilter.values)
            Padding(
              padding: EdgeInsets.only(bottom: t.space1),
              child: LinearSurfaceButton(
                label: f == PlanningFilter.deferred ? '本期顺延 · 选择参考日期' : f.label,
                isActive: c.filter == f,
                touchTarget: true,
                onTap: () => Navigator.pop(dialog, f),
              ),
            ),
        ],
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice != PlanningFilter.deferred) {
    c.setFilter(choice);
    return;
  }
  final day = await showTargetPeriodPickerDialog(
    context,
    granularity: Granularity.day,
    initialPeriodKey: Granularity.day.periodKeyForDate(c.anchor),
    today: c.data.today,
    title: '选择顺延任务所在的日、周、月、年',
  );
  if (day != null && context.mounted) {
    c.setFilter(choice, date: Granularity.day.tryParsePeriodRange(day)!.start);
  }
}
