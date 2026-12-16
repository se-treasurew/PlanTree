import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/plan_batch.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/services/planning_parent_service.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_dialog.dart';

extension EditLabel on EditKind {
  String get label => switch (this) {
    EditKind.reparent => '改挂',
    EditKind.reschedule => '改期',
    EditKind.defer => '顺延',
    EditKind.order => '排序',
    EditKind.content => '编辑',
  };
}

Future<bool> confirmWorkspaceEdit(
  BuildContext context,
  EditPreview preview,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => _EditPreviewDialog(preview),
  );
  return result ?? false;
}

class _EditPreviewDialog extends StatelessWidget {
  const _EditPreviewDialog(this.preview);
  final EditPreview preview;

  String _description(TaskChange c) {
    const parents = PlanningParentService();
    final data = preview.edit.data;
    final before = c.before;
    final after = c.after;
    if (preview.edit.kind == EditKind.reparent) {
      final from = parents.title(data, before.parent);
      final to = parents.title(data, after.parent);
      return '$from → $to';
    }
    if (preview.edit.kind == EditKind.order) {
      final rank = preview.ranks[before.id];
      return rank == null ? '整理排序间隔' : '第 ${rank.before} 位 → 第 ${rank.after} 位';
    }
    return '${before.periodKey} → ${after.periodKey}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final edit = preview.edit;
    final kind = edit.kind;
    final order = kind == EditKind.order;
    final move = kind == EditKind.reparent;
    final period = kind == EditKind.defer || kind == EditKind.reschedule;
    final impact = preview.changes.length;
    final caption = AppTheme.tabular(
      text.bodySmall!.copyWith(color: t.textSecondary),
    );
    return PlanningDialog(
      scroll: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: Padding(
          padding: EdgeInsets.all(t.space3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView.builder(
                  itemCount: impact + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: EdgeInsets.only(bottom: t.space3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: t.space2,
                          children: [
                            Text('${kind.label}预览', style: text.titleMedium),
                            Text(
                              '已选 ${edit.taskIds.length} 项 · 将写入 $impact 项任务',
                              style: AppTheme.tabular(text.titleSmall!),
                            ),
                            if (move)
                              const Text('仅改挂所选分支的最上级。下级跟随原上级，所有周期保持不变。'),
                            if (order)
                              Text(
                                '按周期内的清单顺序计算。${preview.ranks.length} 项所选任务改变位置，保留计划历史。',
                                style: caption,
                              ),
                            if (period)
                              Text(
                                kind == EditKind.defer
                                    ? '每项顺延一次，保留原定周期、上级和时段。'
                                    : '上级和时段保持不变，不增加顺延次数。',
                              ),
                            if (period && preview.reminders > 0)
                              Text(
                                '${preview.reminders} 项提醒按新周期重新计算。',
                                style: caption,
                              ),
                            if (preview.following > 0)
                              Text(
                                '另有 ${preview.following} 项下级保留原关联和周期。',
                                style: caption,
                              ),
                            if (preview.crossPeriod > 0)
                              Text(
                                '调整后有 ${preview.crossPeriod} 项任务与上级跨期。',
                                style: caption.copyWith(
                                  color: t.semanticOverdue,
                                ),
                              ),
                          ],
                        ),
                      );
                    }
                    final change = preview.changes[index - 1];
                    final before = change.before;
                    return Container(
                      padding: EdgeInsets.symmetric(vertical: t.space2),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: t.borderSubtle,
                            width: t.borderWidth,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: t.space1,
                        children: [
                          Text(before.title, style: text.bodyMedium),
                          Text(
                            '${before.granularity.label}任务 · ${period ? '' : '${before.periodKey} · '}${_description(change)}',
                            style: caption,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              SizedBox(height: t.space2),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: t.space2,
                runSpacing: t.space1,
                children: [
                  LinearSurfaceButton(
                    label: '取消',
                    touchTarget: true,
                    onTap: () => Navigator.pop(context, false),
                  ),
                  LinearSurfaceButton(
                    label: '确认${kind.label}',
                    isPrimary: true,
                    touchTarget: true,
                    onTap: () => Navigator.pop(context, true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
