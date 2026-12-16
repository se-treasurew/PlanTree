import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/plan_batch.dart';
import '../../../domain/models/schedule_overlap.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/services/planning_branch_service.dart';
import '../../widgets/schedule_overlap_dialog.dart';
import 'planning_batch_dialog.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

/// Release the database transaction while the user decides. Keep all approvals
/// for this attempt only and recheck all conflicts on the next attempt.
Future<bool> withPlanningConflicts(
  BuildContext context,
  Future<void> Function(List<ScheduleOverlapApproval>) save,
) async {
  final approvals = <ScheduleOverlapApproval>[];
  while (context.mounted) {
    try {
      await save(approvals);
      return true;
    } on ScheduleOverlapException catch (e) {
      if (!context.mounted) return false;
      final accepted = await showScheduleOverlapDialog(
        context,
        periodKey: e.periodKey,
        startMinute: e.startMinute,
        endMinute: e.endMinute,
        touchTarget: MediaQuery.sizeOf(context).width < 960,
        conflicts: [
          for (final t in e.conflicts)
            (
              title: t.title,
              startMinute: t.startMinute!,
              endMinute: t.endMinute!,
            ),
        ],
      );
      if (!accepted) return false;
      approvals.add(e.approval);
    }
  }
  return false;
}

Future<void> runPlanningBranch(
  BuildContext context,
  PreviewController c,
  TaskParent root,
  PlanAction action, {
  String? period,
}) async {
  final impact = const PlanningBranchService().inspect(c.data, root);
  final plan = await confirmBranch(context, impact, action, period: period);
  if (plan == null || !context.mounted || !identical(impact.data, c.data)) {
    return;
  }
  PlanReceipt? receipt;
  final saved = await withPlanningConflicts(
    context,
    (approvals) => c.saveLocal((repo) async {
      receipt = await repo.apply(plan, approvals: approvals);
      return impact.key;
    }),
  );
  final change = receipt;
  if (!context.mounted || !saved || change == null) return;
  if (c is WorkspaceTreeController) c.editor.remember(change);
  final message = switch (action) {
    PlanAction.archive => '已归档，可在目标树的「已归档」中查看',
    PlanAction.unarchive => '已取消归档',
    PlanAction.defer => '已顺延至 $period，原安排保留在时间树中',
    PlanAction.reschedule => '已改期至 $period',
    PlanAction.cancel => '已取消任务',
    PlanAction.reopen => '已恢复待办',
    PlanAction.complete => '已完成「${impact.title}」',
  };
  final result = plan.children.isEmpty
      ? message
      : '$message · 已处理 ${plan.children.length} 项下级';
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        elevation: 0,
        duration: const Duration(seconds: 7),
        content: Text(result, maxLines: 3, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () => unawaited(_undo(context, c, change)),
        ),
      ),
    );
}

Future<void> _undo(
  BuildContext context,
  PreviewController c,
  PlanReceipt change,
) async {
  if (c.saving || !c.data.isLocal) return;
  if (c is WorkspaceTreeController) {
    if (identical(c.editor.receipt, change)) await _reverseTasks(context, c);
    return;
  }
  try {
    final saved = await withPlanningConflicts(
      context,
      (a) => c.saveLocal((repo) async {
        await repo.undo(change, approvals: a);
        return change.rootKey;
      }),
    );
    if (saved && context.mounted) planningMessage(context, '已撤销本次操作');
  } catch (e) {
    if (context.mounted) planningMessage(context, planningError(e));
  }
}

Future<void> reverseWorkspace(
  BuildContext context,
  WorkspaceTreeController c,
) async {
  if (!c.editor.canReverse || c.layout.motion.value != null || c.saving) return;
  if (c.layout.canReverse) {
    await c.layout.reverse();
  } else {
    await _reverseTasks(context, c);
  }
}

Future<void> _reverseTasks(
  BuildContext context,
  WorkspaceTreeController c,
) async {
  final previous = c.editor.receipt;
  if (previous == null || !c.editor.canReverse || c.saving) return;
  final label = c.editor.redo ? '重做' : '撤销';
  ScaffoldMessenger.of(context).removeCurrentSnackBar();
  try {
    final saved = await withPlanningConflicts(
      context,
      (a) => c.editor.reverse(previous, a),
    );
    if (saved && context.mounted) planningMessage(context, '已$label本次操作');
  } catch (error) {
    if (context.mounted) planningMessage(context, planningError(error));
  }
}
