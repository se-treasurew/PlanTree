import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/planning_edit_service.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_dialog.dart';

const _labels = {
  OrderMove.first: '移到最前',
  OrderMove.earlier: '上移一位',
  OrderMove.later: '下移一位',
  OrderMove.last: '移到最后',
};

Future<OrderMove?> chooseOrderMove(BuildContext context) =>
    showDialog<OrderMove>(
      context: context,
      builder: (dialog) => PlanningDialog(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: context.tokens.space2,
          children: [
            Text('同周期排序', style: Theme.of(context).textTheme.titleMedium),
            const Text('各周期分别排序，选中项保持相对顺序。日历中按状态或时段分组的清单仍优先按分组展示。'),
            for (final move in _labels.entries)
              LinearSurfaceButton(
                label: move.value,
                touchTarget: true,
                onTap: () => Navigator.pop(dialog, move.key),
              ),
            LinearSurfaceButton(
              label: '取消',
              touchTarget: true,
              onTap: () => Navigator.pop(dialog),
            ),
          ],
        ),
      ),
    );

Future<PlanningEdit?> chooseEditPeriods(
  BuildContext context,
  PlanningSnapshot data,
  Set<String> ids, {
  required bool defer,
}) async {
  final latest = <Granularity, String>{};
  for (final id in ids) {
    final t = data.tasks[id]!;
    if (t.periodKey.compareTo(latest[t.granularity] ?? '') > 0) {
      latest[t.granularity] = t.periodKey;
    }
  }
  final chosen = <Granularity, String>{};
  final t = context.tokens;
  final style = Theme.of(context).textTheme;
  final label = defer ? '顺延' : '改期';
  const service = PlanningEditService();
  return showDialog<PlanningEdit>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, setState) {
        void shift(int delta) {
          try {
            final targets = service.shifted(data, ids, delta);
            Navigator.pop(
              dialog,
              PlanningEdit.period(data, targets, defer: defer),
            );
          } catch (e) {
            planningMessage(context, planningError(e));
          }
        }

        Future<void> pick(Granularity scale) async {
          final initial = latest[scale]!;
          final result = await showTargetPeriodPickerDialog(
            context,
            granularity: scale,
            initialPeriodKey: chosen[scale] ?? initial,
            strictlyAfterPeriodKey: defer ? initial : null,
            today: data.today,
            title: '选择${scale.label}任务的目标周期',
          );
          if (context.mounted && result != null) {
            setState(() => chosen[scale] = result);
          }
        }

        return PlanningDialog(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: t.space2,
            children: [
              Text('批量$label', style: style.titleMedium),
              Text(defer ? '每项任务单独增加一次顺延，保留原定周期和上级。' : '改期保留上级和时段，不增加顺延次数。'),
              SizedBox(height: t.space1),
              Text('按每项任务的原周期平移', style: style.titleSmall),
              Row(
                spacing: t.space2,
                children: [
                  if (!defer)
                    Expanded(
                      child: LinearSurfaceButton(
                        label: '各提前一期',
                        onTap: () => shift(-1),
                        touchTarget: true,
                      ),
                    ),
                  Expanded(
                    child: LinearSurfaceButton(
                      label: defer ? '各顺延一期' : '各推后一期',
                      onTap: () => shift(1),
                      touchTarget: true,
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.space1),
              Text('或为每种粒度指定同一目标周期', style: style.titleSmall),
              for (final scale in Granularity.values)
                if (latest.containsKey(scale))
                  Row(
                    spacing: t.space2,
                    children: [
                      Text(
                        '${scale.label}任务',
                        style: AppTheme.tabular(style.bodyMedium!),
                      ),
                      Expanded(
                        child: LinearSurfaceButton(
                          icon: Icons.calendar_today_outlined,
                          label: chosen[scale] ?? '选择周期',
                          onTap: () => pick(scale),
                          touchTarget: true,
                        ),
                      ),
                    ],
                  ),
              SizedBox(height: t.space1),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: t.space2,
                runSpacing: t.space1,
                children: [
                  LinearSurfaceButton(
                    label: '取消',
                    touchTarget: true,
                    onTap: () => Navigator.pop(dialog),
                  ),
                  LinearSurfaceButton(
                    label: '预览指定周期',
                    isPrimary: true,
                    touchTarget: true,
                    onTap: chosen.length != latest.length
                        ? null
                        : () => Navigator.pop(
                            dialog,
                            PlanningEdit.period(data, {
                              for (final id in ids)
                                id: chosen[data.tasks[id]!.granularity]!,
                            }, defer: defer),
                          ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}
