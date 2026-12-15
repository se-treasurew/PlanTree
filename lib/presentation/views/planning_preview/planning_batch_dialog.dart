import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/plan_batch.dart';
import '../../../domain/services/planning_branch_service.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_batch_labels.dart';
import 'planning_child_choice.dart';
import 'planning_dialog.dart';

Future<PlanBatch?> confirmBranch(
  BuildContext context,
  BranchImpact impact,
  PlanAction action, {
  String? period,
}) async {
  if (!action.offersChildren || impact.pending.isEmpty) {
    return PlanBatch(impact: impact, action: action, period: period);
  }
  return showDialog<PlanBatch>(
    context: context,
    builder: (_) =>
        _BranchDialog(impact: impact, action: action, period: period),
  );
}

class _BranchDialog extends StatefulWidget {
  const _BranchDialog({
    required this.impact,
    required this.action,
    this.period,
  });
  final BranchImpact impact;
  final PlanAction action;
  final String? period;
  @override
  State<_BranchDialog> createState() => _BranchDialogState();
}

class _BranchDialogState extends State<_BranchDialog> {
  static const _branches = PlanningBranchService();
  BranchImpact get impact => widget.impact;
  PlanAction get action => widget.action;
  final decisions = <String, ChildDecision>{};
  bool directOnly = false;
  String preset = 'keep';

  void _select(String next) => setState(() {
    preset = next;
    decisions.clear();
    if (next == 'detach') {
      decisions.addAll(
        _branches.separatePending(impact, directOnly: directOnly),
      );
    } else if (next == 'complete' || next == 'cancel') {
      for (final t in directOnly ? impact.direct : impact.pending) {
        decisions[t.id] = next == 'complete'
            ? const ChildDecision.complete()
            : const ChildDecision.cancel();
      }
    }
  });

  Widget _header(BuildContext context) {
    final t = context.tokens;
    final styles = Theme.of(context).textTheme;
    final archive = action == PlanAction.archive;
    final preserve = action.changesPeriod
        ? '保留原时间'
        : archive
        ? '保留待办'
        : '只处理上级';
    final touch = MediaQuery.sizeOf(context).width < 960;
    Widget choice(String key, String label) => LinearSurfaceButton(
      label: label,
      compact: true,
      touchTarget: touch,
      isActive: preset == key,
      onTap: () => _select(key),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${action.verb}「${impact.title}」', style: styles.titleMedium),
        if (widget.period != null)
          Text(
            '${impact.task!.periodKey} → ${widget.period}',
            style: AppTheme.tabular(styles.bodyMedium!),
          ),
        SizedBox(height: t.space2),
        Text(
          [
            '下级待办 ${impact.pending.length} 项',
            '逾期 ${impact.overdue} 项',
            '已排期 ${impact.scheduled} 项',
            if (impact.reminders > 0) '有提醒 ${impact.reminders} 项',
          ].join(' · '),
          style: AppTheme.tabular(
            styles.bodySmall!.copyWith(color: t.textSecondary),
          ),
        ),
        SizedBox(height: t.space2),
        Text(
          archive
              ? '整条分支将收进「已归档」。保留的待办仍在时间视图中，排期和提醒设置不变。'
              : action.changesPeriod
              ? '下级不会随上级移动。可逐项改期，顺延次数不变。'
              : '只处理选中的待办。已完成和已取消的下级保持原样。',
        ),
        SizedBox(height: t.space3),
        if (impact.pending.length != impact.direct.length) ...[
          Wrap(
            spacing: t.space2,
            runSpacing: t.space1,
            children: [
              for (final direct in [false, true])
                LinearSurfaceButton(
                  label: direct
                      ? '仅直属（${impact.direct.length}）'
                      : '全部层级（${impact.pending.length}）',
                  isActive: direct == directOnly,
                  compact: true,
                  touchTarget: touch,
                  onTap: () {
                    if (direct == directOnly) return;
                    directOnly = direct;
                    _select('keep');
                  },
                ),
            ],
          ),
          SizedBox(height: t.space2),
        ],
        Wrap(
          spacing: t.space2,
          runSpacing: t.space1,
          children: [
            choice('keep', preserve),
            if (action == PlanAction.complete) choice('complete', '一并完成'),
            if (archive) choice('detach', '移为独立任务'),
            if (!action.changesPeriod) choice('cancel', '取消下级待办'),
          ],
        ),
        SizedBox(height: t.space3),
        Text('逐项调整', style: styles.titleSmall),
        if (directOnly && impact.direct.isEmpty)
          const Text('没有直属待办，较深层的待办将保持原样。'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final visible = directOnly ? impact.direct : impact.pending;
    final preview = _branches.preview(impact, decisions, widget.period);
    final touch = MediaQuery.sizeOf(context).width < 960;
    final danger = decisions.values.any((c) => c.action == ChildAction.cancel);
    return PlanningDialog(
      scroll: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.all(t.space4),
                itemCount: visible.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) return _header(context);
                  final task = visible[i - 1];
                  return PlanningChildChoice(
                    task: task,
                    impact: impact,
                    action: action,
                    preview: preview,
                    decision: decisions[task.id],
                    onChanged: (choice) => setState(() {
                      preset = 'manual';
                      if (choice == null) {
                        decisions.remove(task.id);
                      } else {
                        decisions[task.id] = choice;
                      }
                    }),
                  );
                },
              ),
            ),
            Container(color: t.borderSubtle, height: t.borderWidth),
            Padding(
              padding: EdgeInsets.all(t.space3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    branchSummary(action, decisions, impact, preview),
                    style: AppTheme.tabular(
                      Theme.of(context).textTheme.bodySmall!.copyWith(
                        color: danger ? t.semanticOverdue : t.textSecondary,
                      ),
                    ),
                  ),
                  SizedBox(height: t.space2),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: t.space2,
                    runSpacing: t.space1,
                    children: [
                      LinearSurfaceButton(
                        label: '返回',
                        touchTarget: touch,
                        onTap: () => Navigator.pop(context),
                      ),
                      LinearSurfaceButton(
                        key: const ValueKey('commit-branch'),
                        label: '确认${action.verb}',
                        touchTarget: touch,
                        isPrimary: !danger,
                        isDanger: danger,
                        onTap: () => _confirm(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirm(BuildContext context) {
    final batch = PlanBatch(
      impact: impact,
      action: action,
      period: widget.period,
      children: decisions,
    );
    Navigator.pop(context, batch);
  }
}
