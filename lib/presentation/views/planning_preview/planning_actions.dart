import 'package:material_ui/material_ui.dart';

import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/models/task_status.dart';
import '../../../domain/repositories/planning_repository.dart';
import 'planning_dialog.dart';
import 'planning_editor.dart';
import 'planning_parent_dialog.dart';
import 'preview_controller.dart';

enum PlanningAction {
  move('更换上级'),
  edit('编辑'),
  complete('标记完成'),
  reopen('恢复待办'),
  archive('归档'),
  unarchive('取消归档'),
  delete('删除');

  const PlanningAction(this.label);
  final String label;
}

Iterable<PlanningAction> planningActions(TreeDisplayNode node) sync* {
  final goal = node.goal;
  final task = node.task;
  if (task == null && goal == null) return;
  if (task != null) yield PlanningAction.move;
  yield PlanningAction.edit;
  if (goal != null || (task!.planRevisionId == null && !task.isCancelled)) {
    yield (goal?.isDone ?? task!.isDone)
        ? PlanningAction.reopen
        : PlanningAction.complete;
  }
  if (goal != null) {
    yield goal.isArchived ? PlanningAction.unarchive : PlanningAction.archive;
  }
  yield PlanningAction.delete;
}

Future<void> performPlanningAction(
  BuildContext context,
  PreviewController c,
  TreeDisplayNode node,
  PlanningAction action,
) async {
  if (!c.data.isLocal || c.saving) return;
  final task = node.task;
  final goal = node.goal;
  try {
    switch (action) {
      case PlanningAction.edit:
        await openPlanningEditor(context, c, editing: node);
      case PlanningAction.move:
        final next = await choosePlanningParent(
          context,
          c.data,
          scale: task!.granularity,
          period: task.periodKey,
          childId: task.id,
          current: task.parent,
        );
        if (next == null || next == task.parent || !context.mounted) return;
        if (!await confirmParentPeriod(
              context,
              c.data,
              next,
              task.granularity,
              task.periodKey,
            ) ||
            !context.mounted) {
          return;
        }
        await c.saveLocal((repo) async {
          await repo.reparent(task, next);
          return node.nodeId;
        }, showGoal: true);
      case PlanningAction.delete:
        final parent = goal == null
            ? TaskParent.task(task!.id)
            : TaskParent.goal(goal.id);
        final count = c.data.tasks.values
            .where((t) => t.parent == parent)
            .length;
        final warning = count == 0 ? '' : '直属的 $count 项任务将变为独立任务，保留下级关系和原有时间。';
        final accepted = await confirmPlanningAction(
          context,
          title: goal == null ? '删除任务' : '删除长期目标',
          message: '确定删除「${node.title}」吗？$warning',
          confirm: '确认删除',
          danger: true,
        );
        if (!accepted || !context.mounted) return;
        await c.saveLocal((repo) async {
          if (goal != null) {
            await repo.changeGoal(goal, GoalAction.delete);
          } else {
            await repo.deleteTask(task!);
          }
          return null;
        });
      case PlanningAction.complete:
      case PlanningAction.reopen:
      case PlanningAction.archive:
      case PlanningAction.unarchive:
        await c.saveLocal((repo) async {
          if (goal != null) {
            final change = switch (action) {
              PlanningAction.complete => GoalAction.complete,
              PlanningAction.reopen => GoalAction.reopen,
              PlanningAction.archive => GoalAction.archive,
              PlanningAction.unarchive => GoalAction.unarchive,
              _ => throw StateError('Unexpected goal action'),
            };
            await repo.changeGoal(goal, change);
          } else {
            await repo.changeStatus(
              task!,
              action == PlanningAction.complete
                  ? TaskStatus.done
                  : TaskStatus.todo,
            );
          }
          return node.nodeId;
        });
    }
  } catch (e) {
    if (context.mounted) planningMessage(context, planningError(e));
  }
}
