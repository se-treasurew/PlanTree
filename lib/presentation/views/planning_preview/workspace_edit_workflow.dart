import 'package:material_ui/material_ui.dart';

import '../../../domain/models/planning_edit.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/planning_drop_service.dart';
import '../../../domain/services/planning_edit_service.dart';
import '../../../domain/services/planning_parent_service.dart';
import 'planning_dialog.dart';
import 'planning_parent_dialog.dart';
import 'planning_workflow.dart';
import 'preview_controller.dart';
import 'workspace_edit_options.dart';
import 'workspace_edit_preview.dart';

const _service = PlanningEditService();

Future<void> confirmGoalDrop(
  BuildContext context,
  WorkspaceTreeController c,
  TaskItem source,
  TreeDisplayNode node,
) async {
  if (c.saving || c.byTime || c.editor.dragCancelled) return;
  const drop = PlanningDropService();
  final result = drop.parentDrop(c.data, source, node);
  final parent = result.parent;
  if (parent == null) {
    planningMessage(context, result.reason!);
    return;
  }
  try {
    final edit = PlanningEdit.move(c.data, [source.id], parent);
    final cross = const PlanningParentService().isCrossPeriod(
      c.data,
      parent,
      source.granularity,
      source.periodKey,
    );
    final ok = await confirmPlanningAction(
      context,
      title: cross ? '确认跨期关联' : '更换上级',
      message:
          '将「${source.title}」移至「${node.title}」。${cross ? '这是跨期关联，上级在 ${node.period}。' : ''}任务和下级的时间保持不变。',
      confirm: '确认改挂',
    );
    if (!ok || !context.mounted) return;
    if (c.byTime ||
        c.saving ||
        drop.parentFor(c.data, source, node) != parent) {
      planningMessage(context, '任务或目标已变化，请重新选择。');
      return;
    }
    await c.editor.execute(edit, showGoal: true);
  } catch (e) {
    if (context.mounted) planningMessage(context, planningError(e));
  }
}

Future<PlanningEdit?> _request(
  BuildContext context,
  PlanningSnapshot data,
  Set<String> ids,
  EditKind kind,
) async {
  switch (kind) {
    case EditKind.reparent:
      final roots = _service.roots(data, ids)
        ..sort((a, b) => b.granularity.index.compareTo(a.granularity.index));
      final task = roots.first;
      final target = await choosePlanningParent(
        context,
        data,
        scale: task.granularity,
        period: task.periodKey,
        childId: task.id,
        current: roots.every((t) => t.parent == task.parent)
            ? task.parent
            : null,
      );
      return target == null ? null : PlanningEdit.move(data, ids, target);
    case EditKind.order:
      final move = await chooseOrderMove(context);
      return move == null ? null : PlanningEdit.sort(data, ids, move);
    case EditKind.reschedule:
    case EditKind.defer:
      if (ids.any((id) => data.tasks[id]?.isTodo != true)) {
        planningMessage(context, '只有待办任务能改期或顺延，请先取消选择已完成或已取消的任务。');
        return null;
      }
      return chooseEditPeriods(
        context,
        data,
        ids,
        defer: kind == EditKind.defer,
      );
    case EditKind.content:
      return null;
  }
}

Future<void> runWorkspaceEdit(
  BuildContext context,
  WorkspaceTreeController c,
  EditKind kind, {
  String? only,
}) async {
  if (c.saving) return;
  if (only == null && c.editor.layoutOnly) {
    planningMessage(context, '这组选取只能调整布局。批量编辑请只选当前任务。');
    return;
  }
  final ids = only == null ? c.editor.taskIds : {only};
  if (ids.isEmpty) return;
  try {
    final edit = await _request(context, c.data, ids, kind);
    if (edit == null || !context.mounted) return;
    final preview = _service.preview(edit);
    if (preview.changes.isEmpty) {
      planningMessage(context, '当前任务已在目标位置，无需调整。');
      return;
    }
    if (!await confirmWorkspaceEdit(context, preview) || !context.mounted) {
      return;
    }
    final saved = await withPlanningConflicts(
      context,
      (approvals) => c.editor.execute(
        edit,
        approvals: approvals,
        showGoal: kind == EditKind.reparent && !c.layout.active,
      ),
    );
    if (!saved || !context.mounted) return;
    planningMessage(
      context,
      '已${kind.label} ${preview.changes.length} 项任务，可撤销本次操作。',
    );
  } catch (error) {
    if (context.mounted) planningMessage(context, planningError(error));
  }
}
