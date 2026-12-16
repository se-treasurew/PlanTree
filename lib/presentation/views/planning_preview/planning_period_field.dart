import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/services/planning_parent_service.dart';
import '../../widgets/linear_action_target.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_parent_dialog.dart';
import 'preview_controller.dart';

List<Granularity> planningScales(TaskItem? parent) => [
  for (final g in Granularity.values.reversed)
    if (parent?.granularity.canBeParentOf(g) ?? true) g,
];

String initialPeriod(
  PreviewController controller,
  Granularity scale,
  TaskItem? parent,
) {
  final today = DateUtils.dateOnly(
    controller is WorkspaceTreeController
        ? controller.anchor
        : controller.data.today,
  );
  if (parent != null) {
    final range = parent.granularity.tryParsePeriodRange(parent.periodKey)!;
    return scale.periodKeyForDate(
      today.isAfter(range.end) || today.isBefore(range.start)
          ? range.start
          : today,
    );
  }
  return scale.periodKeyForDate(
    controller.byTime && !DateUtils.isSameMonth(today, controller.month)
        ? controller.month
        : today,
  );
}

class PlanningPeriodField extends StatelessWidget {
  const PlanningPeriodField({
    super.key,
    required this.controller,
    required this.scale,
    required this.period,
    required this.choices,
    required this.parent,
    required this.onParent,
    required this.onScale,
    required this.onPeriod,
  });
  final PreviewController controller;
  final Granularity scale;
  final String period;
  final List<Granularity> choices;
  final TaskParent parent;
  final ValueChanged<TaskParent> onParent;
  final ValueChanged<Granularity> onScale;
  final ValueChanged<String> onPeriod;

  @override
  Widget build(BuildContext context) {
    const service = PlanningParentService();
    final t = context.tokens;
    final data = controller.data;
    final cross = service.isCrossPeriod(data, parent, scale, period);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.space1,
          runSpacing: t.space1,
          children: [
            for (final choice in choices)
              LinearSurfaceButton(
                label: '${choice.label}任务',
                compact: true,
                isActive: choice == scale,
                onTap: () => onScale(choice),
              ),
          ],
        ),
        SizedBox(height: t.space2),
        LinearSurfaceButton(
          label: period,
          icon: Icons.date_range_outlined,
          onTap: () async {
            FocusScope.of(context).unfocus();
            final value = await showTargetPeriodPickerDialog(
              context,
              granularity: scale,
              initialPeriodKey: period,
              today: data.today,
              title: '选择计划周期',
            );
            if (context.mounted && value != null) onPeriod(value);
          },
        ),
        SizedBox(height: t.space2),
        LinearActionTarget(
          key: const ValueKey('planning-parent'),
          onTap: () async {
            FocusScope.of(context).unfocus();
            final value = await choosePlanningParent(
              context,
              data,
              current: parent,
              scale: scale,
              period: period,
            );
            if (context.mounted && value != null) onParent(value);
          },
          child: Container(
            constraints: BoxConstraints(minHeight: t.touchTargetMin),
            decoration: BoxDecoration(
              border: Border.all(color: t.borderSubtle, width: t.borderWidth),
              borderRadius: BorderRadius.circular(t.radiusMd),
            ),
            padding: EdgeInsets.symmetric(horizontal: t.space2),
            child: Row(
              children: [
                Text('上级', style: Theme.of(context).textTheme.bodySmall),
                SizedBox(width: t.space3),
                Expanded(
                  child: Text(
                    service.title(data, parent),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (cross)
                  Text(
                    '跨期',
                    style: AppTheme.tabular(
                      Theme.of(context).textTheme.bodySmall!
                          .copyWith(color: t.semanticOverdue),
                    ),
                  ),
                Icon(Icons.chevron_right, size: 16, color: t.textSecondary),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
