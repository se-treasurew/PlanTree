import '../models/domain_exception.dart';
import '../models/plan_batch.dart';
import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import '../models/task_parent.dart';
import 'task_lifecycle_service.dart';
import 'task_relation_service.dart';

typedef BranchPreview = ({Set<String> followsParent, Set<String> crossPeriod});

/// Walk all live descendants even beneath completed or cancelled parents.
class PlanningBranchService {
  const PlanningBranchService();
  static const _lifecycle = TaskLifecycleService();

  BranchImpact inspect(PlanningSnapshot data, TaskParent root) {
    if (!data.tasks.containsKey(root.taskId) &&
        !data.goals.containsKey(root.goalId)) {
      throw const DomainValidationException('上级不存在或已删除，请重新查看。');
    }
    final children = <TaskParent, List<TaskItem>>{};
    for (final t in data.tasks.values) {
      (children[t.parent] ??= []).add(t);
    }
    final all = <TaskItem>[];
    var overdue = 0;
    var scheduled = 0;
    var reminders = 0;
    final seen = <String>{};
    void visit(TaskParent key) {
      for (final task in children[key] ?? const <TaskItem>[]) {
        if (!seen.add(task.id)) {
          throw const DomainValidationException('任务关系中存在循环。');
        }
        all.add(task);
        if (task.isTodo) {
          if (_lifecycle.isOverdue(task, data.today)) overdue++;
          if (task.isScheduled) scheduled++;
          if (task.hasReminder) reminders++;
        }
        visit(TaskParent.task(task.id));
      }
    }

    visit(root);
    return BranchImpact(
      data: data,
      root: root,
      descendants: all,
      overdue: overdue,
      scheduled: scheduled,
      reminders: reminders,
    );
  }

  /// Detach the first pending task of each chain only. When a completed
  /// intermediary has open grandchildren they still need a way out.
  Map<String, ChildDecision> separatePending(
    BranchImpact impact, {
    bool directOnly = false,
  }) {
    final moved = <String>{};
    final decisions = <String, ChildDecision>{};
    for (final t in impact.descendants) {
      if (moved.contains(t.parentId)) {
        moved.add(t.id);
      } else if (t.isTodo && (!directOnly || t.parent == impact.root)) {
        moved.add(t.id);
        decisions[t.id] = const ChildDecision.move(TaskParent.independent());
      }
    }
    return decisions;
  }

  /// Include indirect effects in the confirmation. A task can keep its own
  /// parent and still leave the branch, or end up outside that parent's period.
  BranchPreview preview(
    BranchImpact impact,
    Map<String, ChildDecision> decisions,
    String? period,
  ) {
    final moved = <String>{};
    final follows = <String>{};
    final cross = <String>{};
    for (final task in impact.descendants) {
      final choice = decisions[task.id];
      if (choice?.action == ChildAction.move) {
        moved.add(task.id);
      } else if (moved.contains(task.parentId)) {
        moved.add(task.id);
        if (task.isTodo && choice == null) follows.add(task.id);
      }
      if (period == null || !task.isTodo) continue;
      final parent = impact.data.tasks[task.parentId];
      if (parent == null) continue;
      final parentPeriod = task.parent == impact.root
          ? period
          : decisions[parent.id]?.period ?? parent.periodKey;
      if (!const TaskRelationService().isParentPeriodMatching(
        childGranularity: task.granularity,
        childPeriodKey: choice?.period ?? task.periodKey,
        parent: parent.copyWith(periodKey: parentPeriod),
      )) {
        cross.add(task.id);
      }
    }
    return (
      followsParent: Set.unmodifiable(follows),
      crossPeriod: Set.unmodifiable(cross),
    );
  }

  /// Notifications are local delivery state, independent of user edits.
  bool sameVersion(TaskItem? current, TaskItem expected) =>
      current != null &&
      current.copyWith(notifiedAtUtcMs: expected.notifiedAtUtcMs) == expected;

  void checkPreview(PlanBatch plan, PlanningSnapshot latest) {
    final previous = plan.impact;
    final actual = inspect(latest, previous.root);
    if ((previous.task != null && !sameVersion(actual.task, previous.task!)) ||
        actual.goal?.updatedAtUtcMs != previous.goal?.updatedAtUtcMs) {
      throw const DomainValidationException('上级已变化，请重新查看。');
    }
    if (plan.action.offersChildren) {
      if (previous.descendants.length != actual.descendants.length ||
          previous.descendants.any(
            (t) => !sameVersion(latest.tasks[t.id], t),
          )) {
        throw const DomainValidationException('下级任务已变化，请重新核对后再操作。');
      }
    }
    if (plan.children.isEmpty) return;
    final eligible = previous.pending.map((t) => t.id).toSet();
    final subtree = previous.descendants.map((t) => t.id).toSet();
    for (final entry in plan.children.entries) {
      final decision = entry.value;
      final allowed = switch (plan.action) {
        PlanAction.archive =>
          decision.action == ChildAction.move ||
              decision.action == ChildAction.cancel,
        PlanAction.cancel => decision.action == ChildAction.cancel,
        PlanAction.complete => decision.action != ChildAction.reschedule,
        PlanAction.defer ||
        PlanAction.reschedule => decision.action == ChildAction.reschedule,
        _ => false,
      };
      if (!eligible.contains(entry.key) || !allowed) {
        throw const DomainValidationException('只能处理本次已核对的下级待办。');
      }
      if (decision.action == ChildAction.move) {
        final target = decision.parent;
        if (target == null ||
            target == previous.root ||
            subtree.contains(target.taskId)) {
          throw const DomainValidationException('请移至独立任务或此分支之外的上级。');
        }
        if (target.taskId case final id?) {
          final parent = previous.data.tasks[id];
          if (parent == null || !sameVersion(latest.tasks[id], parent)) {
            throw const DomainValidationException('所选上级已变化，请重新选择。');
          }
        }
        if (target.goalId case final id?) {
          if (latest.goals[id]?.updatedAtUtcMs !=
              previous.data.goals[id]?.updatedAtUtcMs) {
            throw const DomainValidationException('所选长期目标已变化，请重新选择。');
          }
        }
      }
    }
  }
}
