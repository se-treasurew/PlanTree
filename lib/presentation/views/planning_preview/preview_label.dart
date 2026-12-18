import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../widgets/period_formatters.dart';

class PreviewLabel {
  const PreviewLabel(this.icon, this.color, this.caption, this.type);
  final IconData icon;
  final Color color;
  final String caption;
  final String type;

  factory PreviewLabel.forNode(
    TreeDisplayNode node,
    DateTime today,
    AppTokens t, {
    bool colors = true,
  }) {
    switch (node.kind) {
      case DisplayKind.goal:
        final goal = node.goal!;
        final caption = [
          '长期目标',
          if (goal.isDone) '已完成',
          if (goal.isArchived) '已归档',
        ].join(' · ');
        return PreviewLabel(
          goal.isArchived
              ? Icons.archive_outlined
              : goal.isDone
              ? Icons.check_circle_outline
              : Icons.flag_outlined,
          goal.isArchived
              ? t.textMuted
              : goal.isDone
              ? t.semanticDone
              : !colors || goal.color == null
              ? t.accentPrimary
              : t.taskColor(goal.color!),
          goal.isDone && node.pendingBelow > 0
              ? '已完成 · 余 ${node.pendingBelow} 项'
              : caption,
          caption,
        );
      case DisplayKind.archive:
        return PreviewLabel(
          Icons.inventory_2_outlined,
          t.textSecondary,
          '已归档 · ${node.children.length} 个分支',
          '归档分组',
        );
      case DisplayKind.independent:
        return PreviewLabel(
          Icons.inbox_outlined,
          t.textSecondary,
          '未挂载 · ${node.children.length} 项',
          '独立分组',
        );
      case DisplayKind.period:
        final scale = node.scale!;
        final span = scale.tryParsePeriodRange(node.period!)!;
        String md(DateTime date) => '${date.month}/${date.day}';
        final periodType = switch (scale) {
          Granularity.year => '年度安排',
          Granularity.month => '月度安排',
          Granularity.week => '每周安排',
          Granularity.day => '当日安排',
        };
        return PreviewLabel(
          Icons.calendar_today_outlined,
          t.accentPrimary,
          scale == Granularity.week
              ? '${md(span.start)} – ${md(span.end)}'
              : periodType,
          periodType,
        );
      case DisplayKind.history:
        final record = node.record!;
        final marker = record.wasOverdue
            ? '曾逾期'
            : record.action == 'defer'
            ? '已顺延'
            : record.description;
        return PreviewLabel(
          Icons.history,
          record.wasOverdue ? t.semanticOverdue : t.textSecondary,
          '$marker → ${record.destination}',
          '历史安排',
        );
      case DisplayKind.task:
        final task = node.task!;
        final overdue = const TaskLifecycleService().isOverdue(task, today);
        final done = task.isDone;
        final deferred = task.deferCount > 0;
        final status = overdue
            ? '逾期 · '
            : task.isTodo
            ? ''
            : '${task.status.label} · ';
        final state = node.archivedBy != null ? '归档 · ' : '';
        final key = node.previous != null && node.previous!.action != 'defer'
            ? '${node.previous!.origin} → ${task.periodKey}'
            : deferred
            ? PeriodFormatters.compactDeferRange(task)
            : task.periodKey;
        return PreviewLabel(
          done
              ? Icons.check_circle_outline
              : task.isCancelled
              ? Icons.block
              : overdue
              ? Icons.error_outline
              : deferred
              ? Icons.redo
              : Icons.radio_button_unchecked,
          done
              ? t.semanticDone
              : overdue
              ? t.semanticOverdue
              : task.isCancelled
              ? t.textMuted
              : colors && task.color != null
              ? t.taskColor(task.color!)
              : t.textSecondary,
          !task.isTodo && node.pendingBelow > 0
              ? '${task.periodKey} · 余 ${node.pendingBelow} 项'
              : '$status$state${task.granularity.label} · $key',
          '${task.granularity.label}任务',
        );
    }
  }
}
