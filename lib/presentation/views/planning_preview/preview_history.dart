import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import 'preview_controller.dart';

class PreviewHistory extends StatelessWidget {
  const PreviewHistory({
    super.key,
    required this.task,
    required this.controller,
    required this.go,
  });
  final TaskItem task;
  final PreviewController controller;
  final void Function(VoidCallback action) go;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final small = AppTheme.tabular(
      style.bodySmall!.copyWith(color: t.textSecondary),
    );
    final data = controller.data;
    final record = controller.selected?.record;
    final records = data.recordsFor(task.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('计划历史', style: style.titleSmall),
        SizedBox(height: t.space2),
        if (data.readOnly || data.isLocal) ...[
          Text(
            '首次 ${task.originalPeriodKey} · 顺延 ${task.deferCount} 次',
            style: small,
          ),
          SizedBox(height: t.space2),
          if (task.planRevisionId != null)
            Text('已保留计划记录，本版仅显示摘要。', style: small)
          else if (data.readOnly || task.deferCount > 0)
            Text('这份备份仅保留首次周期、当前周期和顺延次数，无法还原中间经过。', style: small),
        ] else if (records.isEmpty)
          Text('当前为首次安排', style: small)
        else ...[
          Text(
            '原定 ${task.originalPeriodKey} · 顺延 ${task.deferCount} 次',
            style: small,
          ),
          SizedBox(height: t.space2),
          for (final visit in records)
            _Visit(
              record: visit,
              active: visit.id == record?.id,
              onTap: () => go(() => controller.locate(task, record: visit)),
            ),
          _Visit(
            current: task.periodKey,
            active: record == null,
            onTap: () => go(() => controller.locate(task)),
          ),
        ],
      ],
    );
  }
}

class _Visit extends StatelessWidget {
  const _Visit({
    required this.active,
    required this.onTap,
    this.record,
    this.current,
  });
  final PlanRecord? record;
  final String? current;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = AppTheme.tabular(Theme.of(context).textTheme.bodySmall!);
    final color = record == null
        ? t.accentPrimary
        : record!.wasOverdue
        ? t.semanticOverdue
        : t.textSecondary;
    return Padding(
      padding: EdgeInsets.only(bottom: t.space1),
      child: TextButton(
        key: ValueKey('visit-${record?.origin ?? 'current'}'),
        style: TextButton.styleFrom(
          backgroundColor: active ? t.bgSelected : t.bgCanvas,
          padding: EdgeInsets.all(t.space2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(t.radiusMd),
          ),
        ),
        onPressed: onTap,
        child: Row(
          children: [
            Icon(
              record == null ? Icons.radio_button_checked : Icons.history,
              color: color,
              size: 16,
            ),
            SizedBox(width: t.space2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    current ?? record!.origin,
                    style: style.copyWith(
                      color: t.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    record == null
                        ? '当前安排'
                        : record!.wasOverdue
                        ? '曾逾期 · 已顺延'
                        : '提前顺延',
                    style: style.copyWith(color: color),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: t.textSecondary, size: 16),
          ],
        ),
      ),
    );
  }
}
