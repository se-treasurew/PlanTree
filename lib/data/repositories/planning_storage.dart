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

Future<List<PlanEvent>> _events(AppDatabase db, List<TaskItem> tasks) async {
  final byId = {for (final task in tasks) task.id: task};
  if (byId.isEmpty) return const [];
  final periods = PlanPeriodIndex();
  return [
    for (final row in await db.select(db.planEvents).get())
      if (byId[row.taskId] case final task?)
        PlanningJournal.read(row, task, periods),
  ];
}

/// Join through the live task id. A soft delete removes the historical
/// occurrence from both projections without discarding its backup data.
Stream<List<PlanRecord>> _watchPeriods(
  AppDatabase db,
  Set<String>? periods,
) async* {
  await requirePlanningScope(db);
  if (periods != null && periods.isEmpty) {
    yield const [];
    return;
  }
  final e = db.planEvents;
  final t = db.tasks;
  final query = db.select(e).join([innerJoin(t, t.id.equalsExp(e.taskId))])
    ..where(e.fromPeriod.equalsExp(e.toPeriod).not() & t.deletedAt.isNull())
    ..orderBy([
      OrderingTerm.asc(e.fromPeriod),
      OrderingTerm.asc(e.occurredAt),
      OrderingTerm.asc(e.id),
    ]);
  if (periods != null) query.where(e.fromPeriod.isIn(periods));
  yield* query.watch().map((rows) {
    final index = PlanPeriodIndex();
    const history = PlanHistoryService();
    return List<PlanRecord>.unmodifiable(
      rows.map((row) {
        final task = LocalTaskRepository.taskFromRow(row.readTable(t));
        final event = PlanningJournal.read(row.readTable(e), task, index);
        return history.occurrence(event, task, index)!;
      }),
    );
  });
}

Future<bool> _empty(AppDatabase db) async =>
    (await db
        .customSelect(
          'SELECT 1 FROM tasks UNION ALL SELECT 1 FROM long_term_goals '
          'UNION ALL SELECT 1 FROM plan_events LIMIT 1',
        )
        .getSingleOrNull()) ==
    null;

Future<Map<String, dynamic>> _export(AppDatabase db) async {
  final tasks = (await db.select(db.tasks).get())
      .map(LocalTaskRepository.taskFromRow)
      .toList();
  final goals = (await db.select(db.longTermGoals).get()).map(_goal);
  final payload = _backup.serialize(
    PlanningBackup(
      goals: goals,
      tasks: tasks,
      events: await _events(db, tasks),
    ),
  );
  return _backup.serialize(_backup.parse(payload));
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
    batch.insertAll(
      db.planEvents,
      data.events.map(PlanningJournal.insert).toList(),
    );
  });
  return data.tasks.length;
}
