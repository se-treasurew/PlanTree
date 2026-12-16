import 'package:material_ui/material_ui.dart';

import '../../../domain/models/granularity.dart';
import '../../../domain/models/plan_batch.dart';
import '../../../domain/models/plan_event.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/repositories/planning_repository.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_dialog.dart';
import 'planning_editor.dart';
import 'planning_parent_dialog.dart';
import 'planning_schedule_dialog.dart';
import 'planning_workflow.dart';
import 'preview_controller.dart';
import 'workspace_edit_workflow.dart';

enum PlanningAction {
  move('更换上级'),
  edit('编辑'),
  sibling('添加同级'),
  select('多选此项'),
  order('同周期排序'),
  complete('标记完成'),
  cancel('取消任务'),
  reopen('恢复待办'),
  defer('顺延'),
  reschedule('改期'),
  schedule('调整时段'),
  copy('复制到…'),
  archive('归档'),
  unarchive('取消归档'),
  delete('删除');

  const PlanningAction(this.label);
  final String label;
}

Iterable<PlanningAction> planningActions(
  TreeDisplayNode node, {
  bool workspace = false,
}) sync* {
  final goal = node.goal;
  final task = node.task;
  if (task == null && goal == null) return;
  yield (goal?.isDone == true || (task != null && !task.isTodo))
      ? PlanningAction.reopen
      : PlanningAction.complete;
  if (task != null && task.isTodo) {
    yield PlanningAction.defer;
    yield PlanningAction.reschedule;
    if (task.granularity == Granularity.day) yield PlanningAction.schedule;
  }
  yield PlanningAction.edit;
  if (workspace && node.archivedBy == null) yield PlanningAction.sibling;
  if (task != null) {
    if (workspace) {
      yield PlanningAction.select;
      yield PlanningAction.order;
    }
    yield PlanningAction.move;
    yield PlanningAction.copy;
    if (task.isTodo) yield PlanningAction.cancel;
  }
  yield (goal?.isArchived ?? task!.isArchived)
      ? PlanningAction.unarchive
      : PlanningAction.archive;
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
      case PlanningAction.sibling:
        await openPlanningEditor(context, c, sibling: task, goal: goal != null);
      case PlanningAction.select:
        if (c is WorkspaceTreeController) c.editor.toggle(initial: task!.id);
      case PlanningAction.order:
        if (c is WorkspaceTreeController) {
          await runWorkspaceEdit(context, c, EditKind.order, only: task!.id);
        }
      case PlanningAction.move:
        if (c is WorkspaceTreeController) {
          await runWorkspaceEdit(context, c, EditKind.reparent, only: task!.id);
          return;
        }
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
      case PlanningAction.schedule:
        final value = await choosePlanningSchedule(context, task!);
        if (!context.mounted || value == null || value == scheduleOf(task)) {
          return;
        }
        await withPlanningConflicts(
          context,
          (approvals) => c.saveLocal((repo) async {
            await repo.schedule(task, value, approval: approvals.lastOrNull);
            return node.nodeId;
          }),
        );
      case PlanningAction.copy:
      case PlanningAction.defer:
      case PlanningAction.reschedule:
        final defer = action == PlanningAction.defer;
        final target = await showTargetPeriodPickerDialog(
          context,
          granularity: task!.granularity,
          initialPeriodKey: defer
              ? const TaskLifecycleService().suggestedDeferTarget(
                  task,
                  c.data.today,
                )
              : task.periodKey,
          today: c.data.today,
          title: '${action == PlanningAction.copy ? '复制' : action.label}至',
          strictlyAfterPeriodKey: defer ? task.periodKey : null,
        );
        if (!context.mounted || target == null) return;
        if (action == PlanningAction.copy) {
          await withPlanningConflicts(
            context,
            (approvals) => c.saveLocal((repo) async {
              final copied = await repo.copyTask(
                task,
                target,
                approval: approvals.lastOrNull,
              );
              return 'task:${copied.id}';
            }),
          );
        } else if (target != task.periodKey) {
          await runPlanningBranch(
            context,
            c,
            TaskParent.task(task.id),
            defer ? PlanAction.defer : PlanAction.reschedule,
            period: target,
          );
        }
      case PlanningAction.complete:
      case PlanningAction.cancel:
      case PlanningAction.reopen:
      case PlanningAction.archive:
      case PlanningAction.unarchive:
        await runPlanningBranch(
          context,
          c,
          TaskParent.fromIds(goalId: goal?.id, parentId: task?.id),
          switch (action) {
            PlanningAction.complete => PlanAction.complete,
            PlanningAction.cancel => PlanAction.cancel,
            PlanningAction.reopen => PlanAction.reopen,
            PlanningAction.archive => PlanAction.archive,
            PlanningAction.unarchive => PlanAction.unarchive,
            _ => throw StateError('Invalid branch action'),
          },
        );
    }
  } catch (e) {
    if (context.mounted) planningMessage(context, planningError(e));
  }
}
