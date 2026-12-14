part of 'local_planning_repository.dart';

const _backup = PlanningBackupService();

LongTermGoal _goal(LongTermGoalRow row) => LongTermGoal(
  row.id,
  row.title,
  note: row.note,
  color: TaskColor.tryParse(row.colorKey),
  sortOrder: row.sortOrder,
  createdAtUtcMs: row.createdAt,
  updatedAtUtcMs: row.updatedAt,
  completedAtUtcMs: row.completedAt,
  archivedAtUtcMs: row.archivedAt,
  deletedAtUtcMs: row.deletedAt,
);

LongTermGoalsCompanion _goalInsert(LongTermGoal goal) =>
    LongTermGoalsCompanion.insert(
      id: goal.id,
      title: goal.title,
      note: Value(goal.note),
      colorKey: Value(goal.color?.key),
      sortOrder: Value(goal.sortOrder),
      status: Value(goal.isDone ? 1 : 0),
      createdAt: goal.createdAtUtcMs,
      updatedAt: goal.updatedAtUtcMs,
      completedAt: Value(goal.completedAtUtcMs),
      archivedAt: Value(goal.archivedAtUtcMs),
      deletedAt: Value(goal.deletedAtUtcMs),
    );

PlanEventsCompanion _eventInsert(PlanEvent event) => PlanEventsCompanion.insert(
  id: event.id,
  taskId: event.taskId,
  previousId: Value(event.previousId),
  action: event.action,
  occurredAt: event.occurredAtUtcMs,
  localDay: event.localDay,
  title: event.title,
  parentPath: jsonEncode(event.parentPath),
  fromPeriod: event.fromPeriod,
  toPeriod: event.toPeriod,
  beforeSchedule: jsonEncode(_backup.scheduleJson(event.beforeSchedule)),
  afterSchedule: jsonEncode(_backup.scheduleJson(event.afterSchedule)),
  beforeStatus: event.beforeStatus.dbValue,
  afterStatus: event.afterStatus.dbValue,
);

Future<bool> _empty(AppDatabase db) async =>
    (await db
        .customSelect(
          'SELECT 1 FROM tasks UNION ALL SELECT 1 FROM long_term_goals '
          'UNION ALL SELECT 1 FROM plan_events LIMIT 1',
        )
        .getSingleOrNull()) ==
    null;

Future<Map<String, dynamic>> _export(AppDatabase db) async {
  final tasks = (await db.select(db.tasks).get()).map(
    LocalTaskRepository.taskFromRow,
  );
  final goals = (await db.select(db.longTermGoals).get()).map(_goal);
  final events = await db.select(db.planEvents).get();
  final payload = _backup.serialize(PlanningBackup(goals: goals, tasks: tasks));
  if (events.isNotEmpty) {
    payload['plan_events'] = [
      for (final row in events)
        <String, dynamic>{
          'id': row.id,
          'task_id': row.taskId,
          'previous_id': row.previousId,
          'action': row.action,
          'occurred_at': row.occurredAt,
          'local_day': row.localDay,
          'title': row.title,
          'parent_path': jsonDecode(row.parentPath),
          'from_period': row.fromPeriod,
          'to_period': row.toPeriod,
          'before_schedule': jsonDecode(row.beforeSchedule),
          'after_schedule': jsonDecode(row.afterSchedule),
          'before_status': row.beforeStatus,
          'after_status': row.afterStatus,
        },
    ];
    return _backup.serialize(_backup.parse(payload));
  }
  return payload;
}

Future<int> _restore(AppDatabase db, Map<String, dynamic> payload) async {
  if (!await _empty(db)) {
    throw const RestoreNotAllowedException('只能恢复到完全空白的本地库，已删除的任务和长期目标也需要保留。');
  }
  final data = _backup.parse(payload);
  await db.batch((batch) {
    batch.insertAll(db.longTermGoals, data.goals.map(_goalInsert).toList());
    batch.insertAll(
      db.tasks,
      data.tasks.map(LocalTaskRepository.taskToInsert).toList(),
    );
    batch.insertAll(db.planEvents, data.events.map(_eventInsert).toList());
  });
  return data.tasks.length;
}
