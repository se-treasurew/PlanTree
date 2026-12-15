import 'package:uuid/uuid.dart';

import 'planning_snapshot.dart';
import 'task_item.dart';
import 'task_parent.dart';

enum PlanAction {
  complete,
  cancel,
  reopen,
  archive,
  unarchive,
  defer,
  reschedule;

  bool get changesPeriod => this == defer || this == reschedule;
  bool get offersChildren => this != reopen && this != unarchive;
}

enum ChildAction { complete, cancel, move, reschedule }

/// An omitted entry means "keep this task". Descendants are never implied by
/// changing a checkbox on a parent.
final class ChildDecision {
  const ChildDecision.complete()
    : action = ChildAction.complete,
      parent = null,
      period = null;
  const ChildDecision.cancel()
    : action = ChildAction.cancel,
      parent = null,
      period = null;
  const ChildDecision.move(this.parent)
    : action = ChildAction.move,
      period = null;
  const ChildDecision.reschedule(this.period)
    : action = ChildAction.reschedule,
      parent = null;
  final ChildAction action;
  final TaskParent? parent;
  final String? period;
}

/// A preview identifies the exact branch and the versions the user reviewed.
final class BranchImpact {
  BranchImpact({
    required this.root,
    required this.data,
    required Iterable<TaskItem> descendants,
    required this.overdue,
    required this.scheduled,
    required this.reminders,
  }) : descendants = List.unmodifiable(descendants);

  final TaskParent root;
  final PlanningSnapshot data;
  final List<TaskItem> descendants;
  final int overdue;
  final int scheduled;
  final int reminders;
  TaskItem? get task => data.tasks[root.taskId];
  LongTermGoal? get goal => data.goals[root.goalId];
  String get title => goal?.title ?? task!.title;
  String get key => goal == null ? 'task:${task!.id}' : 'goal:${goal!.id}';
  late final List<TaskItem> pending = List.unmodifiable(
    descendants.where((t) => t.isTodo),
  );
  late final List<TaskItem> direct = List.unmodifiable(
    pending.where((t) => t.parent == root),
  );
}

/// Keep this instance across overlap confirmations and transport retries.
final class PlanBatch {
  PlanBatch({
    required this.impact,
    required this.action,
    this.period,
    Map<String, ChildDecision> children = const {},
  }) : id = const Uuid().v7(),
       children = Map.unmodifiable(children);

  final String id;
  final BranchImpact impact;
  final PlanAction action;
  final String? period;
  final Map<String, ChildDecision> children;
}

typedef TaskChange = ({TaskItem before, TaskItem after});

/// Short-lived capability to undo the exact successful operation. A second
/// undo or a stale snapshot cannot overwrite subsequent user changes.
final class PlanReceipt {
  PlanReceipt({
    required this.operationId,
    required this.rootKey,
    required this.goalBefore,
    required this.goalVersion,
    required Iterable<TaskChange> changes,
  }) : changes = List.unmodifiable(changes);
  final String operationId;
  final String rootKey;
  final LongTermGoal? goalBefore;
  final int? goalVersion;
  final List<TaskChange> changes;
}
