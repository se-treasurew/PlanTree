import 'package:uuid/uuid.dart';

import 'plan_batch.dart';
import 'planning_snapshot.dart';
import 'task_color.dart';
import 'task_item.dart';
import 'task_parent.dart';

typedef EditContent = ({String title, String? note, TaskColor? color});

enum EditKind { reparent, reschedule, defer, order, content }

enum OrderMove { first, earlier, later, last }

/// Only real task IDs can enter an edit. A retry retains its operation ID and
/// the versions shown before the user opened the confirmation.
final class PlanningEdit {
  PlanningEdit._(
    this.data,
    Iterable<String> ids,
    this.kind, {
    this.parent,
    this.order,
    this.content,
    this.periods = const {},
  }) : id = const Uuid().v7(),
       taskIds = Set.unmodifiable(ids);

  PlanningEdit.move(PlanningSnapshot data, Iterable<String> ids, TaskParent to)
    : this._(data, ids, EditKind.reparent, parent: to);

  PlanningEdit.period(
    PlanningSnapshot data,
    Map<String, String> targets, {
    bool defer = false,
  }) : this._(
         data,
         targets.keys,
         defer ? EditKind.defer : EditKind.reschedule,
         periods: Map.unmodifiable(targets),
       );

  PlanningEdit.sort(PlanningSnapshot data, Iterable<String> ids, OrderMove move)
    : this._(data, ids, EditKind.order, order: move);

  PlanningEdit.content(
    PlanningSnapshot data,
    String taskId,
    EditContent content,
  ) : this._(data, [taskId], EditKind.content, content: content);

  factory PlanningEdit.rename(
    PlanningSnapshot data,
    String taskId,
    String title,
  ) {
    final task = data.tasks[taskId];
    return PlanningEdit.content(data, taskId, (
      title: title,
      note: task?.note,
      color: task?.color,
    ));
  }

  final String id;
  final PlanningSnapshot data;
  final Set<String> taskIds;
  final EditKind kind;
  final TaskParent? parent;
  final OrderMove? order;
  final EditContent? content;
  final Map<String, String> periods;
}

typedef RankChange = ({int before, int after});

final class EditPreview {
  EditPreview({
    required this.edit,
    required Iterable<TaskChange> changes,
    required this.scope,
    required this.following,
    required this.crossPeriod,
    required Map<String, RankChange> ranks,
  }) : changes = List.unmodifiable(changes),
       ranks = Map.unmodifiable(ranks);

  final PlanningEdit edit;
  final List<TaskChange> changes;
  final EditScope scope;
  final int following;
  final int crossPeriod;
  final Map<String, RankChange> ranks;

  Iterable<TaskItem> get selected =>
      edit.taskIds.map((id) => edit.data.tasks[id]!);
  int get reminders => changes.where((c) => c.before.hasReminder).length;
}
