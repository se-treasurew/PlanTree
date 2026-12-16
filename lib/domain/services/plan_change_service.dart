import '../models/domain_exception.dart';
import '../models/plan_batch.dart';
import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import '../models/task_parent.dart';
import '../models/task_status.dart';
import 'planning_branch_service.dart';
import 'task_lifecycle_service.dart';
import 'task_relation_service.dart';

/// Compute only the rows explicitly selected by the user. Reading descendants
/// for impact analysis never implies mutating them.
class PlanChangeService {
  const PlanChangeService();
  static const _lifecycle = TaskLifecycleService();
  static const _branches = PlanningBranchService();

  List<TaskChange> prepare(
    PlanBatch plan,
    PlanningSnapshot latest,
    DateTime now,
  ) {
    _branches.checkPreview(plan, latest);
    final changes = <TaskChange>[];
    final action = plan.action;
    final nowMs = now.millisecondsSinceEpoch;
    final tails = <String, double>{};
    if (action.changesPeriod) {
      for (final t in latest.tasks.values) {
        final current = tails[t.periodKey];
        if (current == null || current < t.sortOrder) {
          tails[t.periodKey] = t.sortOrder;
        }
      }
    }
    TaskItem changePeriod(TaskItem t, String? key, {bool defer = false}) {
      if (!t.isTodo || key == null || key == t.periodKey) {
        throw const DomainValidationException('请选择新的待办周期。');
      }
      _lifecycle.validatePeriodKey(key, t.granularity);
      final sort = (tails[key] ?? 0) + TaskLifecycleService.sortOrderStep;
      tails[key] = sort;
      return defer
          ? _lifecycle.prepareDefer(
              t,
              targetPeriodKey: key,
              targetSortOrder: sort,
              nowUtc: now,
            )
          : t.copyWith(
              periodKey: key,
              sortOrder: sort,
              notifiedAtUtcMs: null,
              updatedAtUtcMs: nowMs,
            );
    }

    TaskItem status(TaskItem t, TaskStatus next) =>
        _lifecycle.prepareStatusChange(t, newStatus: next, nowUtc: now);

    final root = latest.tasks[plan.impact.root.taskId];
    if (root != null) {
      final next = switch (action) {
        PlanAction.complete when root.isTodo => status(root, TaskStatus.done),
        PlanAction.cancel when root.isTodo => status(
          root,
          TaskStatus.cancelled,
        ),
        PlanAction.reopen when !root.isTodo => status(root, TaskStatus.todo),
        PlanAction.archive when !root.isArchived => root.copyWith(
          archivedAtUtcMs: nowMs,
          updatedAtUtcMs: nowMs,
        ),
        PlanAction.unarchive when root.isArchived => root.copyWith(
          archivedAtUtcMs: null,
          updatedAtUtcMs: nowMs,
        ),
        PlanAction.defer || PlanAction.reschedule => changePeriod(
          root,
          plan.period,
          defer: action == PlanAction.defer,
        ),
        _ => throw const DomainValidationException('任务状态已变化，请重新查看。'),
      };
      changes.add((before: root, after: next));
    } else {
      final goal = plan.impact.goal!;
      final valid = switch (action) {
        PlanAction.complete => !goal.isDone,
        PlanAction.reopen => goal.isDone,
        PlanAction.archive => !goal.isArchived,
        PlanAction.unarchive => goal.isArchived,
        _ => false,
      };
      if (!valid) throw const DomainValidationException('长期目标不支持此操作。');
    }
    for (final entry in plan.children.entries) {
      final task = latest.tasks[entry.key]!;
      final decision = entry.value;
      final next = switch (decision.action) {
        ChildAction.complete => status(task, TaskStatus.done),
        ChildAction.cancel => status(task, TaskStatus.cancelled),
        ChildAction.move => move(latest, task, decision.parent!, nowMs),
        ChildAction.reschedule => changePeriod(task, decision.period),
      };
      changes.add((before: task, after: next));
    }
    return changes;
  }

  TaskItem move(
    PlanningSnapshot data,
    TaskItem task,
    TaskParent target,
    int now,
  ) {
    if (target.taskId case final id?) {
      final parent = data.tasks[id];
      const TaskRelationService().validateParentAttachment(
        childGranularity: task.granularity,
        childId: task.id,
        parent: parent,
      );
      if (data.archiveSource(parent!) != null) {
        throw const InvalidParentRelationException('不能将任务移入已归档的分支。');
      }
    }
    if (target.goalId != null &&
        data.goals[target.goalId]?.canAddTasks != true) {
      throw const InvalidParentRelationException('长期目标不存在或已归档。');
    }
    return task.copyWith(
      parentId: target.taskId,
      goalId: target.goalId,
      updatedAtUtcMs: now,
    );
  }

  List<TaskChange> compensate(
    PlanReceipt receipt,
    PlanningSnapshot latest,
    DateTime now,
  ) {
    final changes = <TaskChange>[];
    for (final change in receipt.changes) {
      final before = change.before;
      final current = latest.tasks[before.id];
      if (current == null || !_branches.sameVersion(current, change.after)) {
        throw const DomainValidationException('有任务在操作后发生变化，未撤销任何内容。');
      }
      if (before.parentId != null &&
              !latest.tasks.containsKey(before.parentId) ||
          before.goalId != null && !latest.goals.containsKey(before.goalId)) {
        throw const DomainValidationException('原上级已经不存在，无法撤销。');
      }
      // A delivery arriving since the action must never be sent twice.
      final restored = before.copyWith(
        updatedAtUtcMs: now.millisecondsSinceEpoch > current.updatedAtUtcMs
            ? now.millisecondsSinceEpoch
            : current.updatedAtUtcMs + 1,
        notifiedAtUtcMs: current.periodKey == before.periodKey
            ? current.notifiedAtUtcMs
            : before.notifiedAtUtcMs,
        planRevisionId: current.planRevisionId,
      );
      changes.add((before: current, after: restored));
    }
    return changes;
  }
}
