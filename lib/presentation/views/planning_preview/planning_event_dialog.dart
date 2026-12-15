import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/minute_utils.dart';
import '../../../domain/models/plan_event.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import 'planning_dialog.dart';

String scheduleText(PlanSchedule schedule) {
  if (schedule.start == null || schedule.end == null) return '无时段';
  final span =
      '${MinuteUtils.formatMinuteOfDay(schedule.start!)}–${MinuteUtils.formatMinuteOfDay(schedule.end!)}';
  return switch (schedule.remind) {
    null => span,
    0 => '$span · 准点提醒',
    final n => '$span · 提前 $n 分钟提醒',
  };
}

String _eventTitle(PlanEvent event) => switch (event.action) {
  'create' => '创建任务',
  'copy' => '复制为新任务',
  'schedule' => '调整时段或提醒',
  'reschedule' => '改期',
  'defer' => '顺延',
  'complete' => '完成',
  'catch_up' => '补签完成',
  'cancel' => '取消任务',
  'reopen' => '恢复待办',
  'archive' => '归档',
  'unarchive' => '取消归档',
  'reparent' => '更换上级',
  'undo' => '撤销操作',
  'edit' => '编辑内容',
  _ => '计划变更',
};

String _path(List<String> titles) =>
    titles.isEmpty ? '独立任务' : titles.join(' › ');

Future<void> showPlanEvents(
  BuildContext context,
  List<PlanEvent> events,
  List<PlanRecord> records,
) {
  final closed = {for (final r in records) r.id: r};
  final t = context.tokens;
  final style = Theme.of(context).textTheme;
  final small = AppTheme.tabular(
    style.bodySmall!.copyWith(color: t.textSecondary),
  );
  return showDialog<void>(
    context: context,
    builder: (dialog) => PlanningDialog(
      scroll: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.only(left: t.space4, right: t.space2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '操作记录 · ${events.length} 条',
                      style: style.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭记录',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.pop(dialog),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.all(t.space4),
                itemCount: events.length,
                separatorBuilder: (_, _) => Divider(
                  color: t.borderSubtle,
                  thickness: t.borderWidth,
                  height: t.space6,
                ),
                itemBuilder: (_, i) {
                  final e = events[events.length - 1 - i];
                  final overdue = closed[e.id]?.wasOverdue == true;
                  final before = scheduleText(e.beforeSchedule);
                  final after = scheduleText(e.afterSchedule);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          e.localDay,
                          _eventTitle(e),
                          if (overdue) '曾逾期',
                        ].join(' · '),
                        style: AppTheme.tabular(
                          style.titleSmall!.copyWith(
                            color: overdue ? t.semanticOverdue : t.textPrimary,
                          ),
                        ),
                      ),
                      SizedBox(height: t.space1),
                      Text(
                        e.afterTitle == null
                            ? e.title
                            : '${e.title} → ${e.afterTitle}',
                      ),
                      Text(
                        e.afterParentPath == null
                            ? _path(e.parentPath)
                            : '${_path(e.parentPath)} → ${_path(e.afterParentPath!)}',
                        style: small,
                      ),
                      Text(
                        e.fromPeriod == e.toPeriod
                            ? e.fromPeriod
                            : '${e.fromPeriod} → ${e.toPeriod}',
                        style: small,
                      ),
                      if (e.beforeSchedule != e.afterSchedule ||
                          e.beforeSchedule.start != null)
                        Text(
                          before == after ? before : '$before → $after',
                          style: small,
                        ),
                      if (e.beforeStatus != e.afterStatus)
                        Text(
                          '${e.beforeStatus.label} → ${e.afterStatus.label}',
                          style: small,
                        ),
                      if (e.beforeArchivedAt != e.afterArchivedAt)
                        Text(
                          e.afterArchivedAt == null ? '已移出归档' : '已收入归档',
                          style: small,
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

class PlanningContextInfo extends StatelessWidget {
  const PlanningContextInfo(this.node, this.task, {super.key});
  final TreeDisplayNode node;
  final TaskItem? task;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = AppTheme.tabular(
      Theme.of(context).textTheme.bodySmall!.copyWith(color: t.textSecondary),
    );
    final info = [
      if (node.kind == DisplayKind.archive) '归档保留原路径。仍待办的任务可在时间视图中查看。',
      if (node.archivedBy != null)
        task!.isArchived ? '已归档 · 排期和提醒设置保留' : '上级「${node.archivedBy}」已归档',
      if (node.pendingBelow > 0 &&
          (node.goal?.isDone == true || (task != null && !task!.isTodo)))
        '仍有 ${node.pendingBelow} 项下级待办',
      if (node.task?.isScheduled == true) scheduleText(scheduleOf(node.task!)),
      if (node.record?.schedule?.start != null)
        '当时时段 · ${scheduleText(node.record!.schedule!)}',
      if (node.previous != null)
        '${node.previous!.description} · 来自 ${node.previous!.origin}',
    ];
    if (info.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: t.space2),
      child: Text(info.join('\n'), style: style),
    );
  }
}
