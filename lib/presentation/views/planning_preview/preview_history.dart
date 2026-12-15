import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import 'planning_event_dialog.dart';
import 'preview_controller.dart';

class PreviewHistory extends StatefulWidget {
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
  State<PreviewHistory> createState() => _PreviewHistoryState();
}

class _PreviewHistoryState extends State<PreviewHistory> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final task = widget.task;
    final go = widget.go;
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final small = AppTheme.tabular(
      style.bodySmall!.copyWith(color: t.textSecondary),
    );
    final data = controller.data;
    final record = controller.selected?.record;
    final records = data.recordsFor(task.id);
    final events = data.eventsFor(task.id);
    final visited = <String>{};
    Widget visit(PlanRecord entry) => _Visit(
      key: ValueKey(
        'visit-${visited.add(entry.origin) ? entry.origin : entry.id}',
      ),
      record: entry,
      active: entry.id == record?.id,
      onTap: () => go(() => controller.locate(task, record: entry)),
    );
    final incomplete =
        events.isEmpty ||
        !const {'create', 'copy'}.contains(events.first.action);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('计划历史', style: style.titleSmall),
        SizedBox(height: t.space2),
        if (data.isLocal || data.readOnly || records.isNotEmpty) ...[
          Text(
            '${data.isTrial ? '原定' : '首次'} ${task.originalPeriodKey} · 顺延 ${task.deferCount} 次',
            style: small,
          ),
          SizedBox(height: t.space2),
          if (!data.isTrial &&
              incomplete &&
              (data.readOnly || task.deferCount > 0))
            Text('早期备份仅保留首次周期、当前周期和顺延次数，无法还原中间经过。', style: small),
          if (events.isNotEmpty)
            TextButton(
              onPressed: () => showPlanEvents(context, events, records),
              child: Text('查看操作记录（${events.length}）'),
            ),
        ] else
          Text('当前为首次安排', style: small),
        if (records.isNotEmpty) ...[
          if (records.length <= 3)
            for (final entry in records) visit(entry)
          else ...[
            visit(records.first),
            TextButton(
              key: const ValueKey('expand-journey'),
              onPressed: () => setState(() => expanded = !expanded),
              child: Text(
                expanded ? '收起中间安排' : '展开中间 ${records.length - 2} 次安排',
                style: small,
              ),
            ),
            if (expanded)
              for (final entry in records.skip(1).take(records.length - 2))
                visit(entry)
            else if (record != null &&
                record.id != records.first.id &&
                record.id != records.last.id)
              visit(record),
            visit(records.last),
          ],
          _Visit(
            key: const ValueKey('visit-current'),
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
    super.key,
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
                    record == null ? '当前安排' : record!.description,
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
