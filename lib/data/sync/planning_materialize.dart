part of 'planning_sync.dart';

extension _PlanningMaterialize on PlanningSync {
  Future<void> _materialize(
    Map<_Key, SyncJson?> effective,
    List<SyncJson> events,
    Set<_Key> dirty,
    Map<String, TaskRow> oldTasks,
  ) async {
    final tasks = <SyncJson>[];
    final remove = <_Key>[];
    for (final item in effective.entries) {
      final data = item.value;
      if (data == null) {
        remove.add(item.key);
      } else if (item.key.$1 == 'goal') {
        await _db
            .into(_db.longTermGoals)
            .insertOnConflictUpdate(
              LongTermGoalsCompanion.insert(
                id: item.key.$2,
                title: data['title']! as String,
                note: Value(data['note'] as String?),
                colorKey: Value(data['color_key'] as String?),
                sortOrder: Value((data['sort_order']! as num).toDouble()),
                status: Value(data['status']! as int),
                createdAt: data['created_at']! as int,
                updatedAt: data['updated_at']! as int,
                completedAt: Value(data['completed_at'] as int?),
                archivedAt: Value(data['archived_at'] as int?),
                deletedAt: Value(data['deleted_at'] as int?),
              ),
            );
      } else {
        tasks.add(data);
      }
    }
    tasks.sort(
      (a, b) => (b['granularity']! as int).compareTo(a['granularity']! as int),
    );
    for (final task in tasks) {
      final id = task['id']! as String;
      final old =
          oldTasks[id] ??
          await (_db.select(
            _db.tasks,
          )..where((t) => t.id.equals(id))).getSingleOrNull();
      await _db
          .into(_db.tasks)
          .insertOnConflictUpdate(
            toTaskCompanion(task, old, dirty: dirty.contains((taskEntity, id))),
          );
    }
    // Only provisional, never-accepted creations can disappear here.
    final ids = remove
        .where((k) => k.$1 == taskEntity)
        .map((k) => k.$2)
        .toList();
    if (ids.isNotEmpty) {
      await (_db.delete(_db.tasks)..where((t) => t.id.isIn(ids))).go();
    }
    for (final key in remove.where((k) => k.$1 == 'goal')) {
      await (_db.delete(
        _db.longTermGoals,
      )..where((g) => g.id.equals(key.$2))).go();
    }

    final periods = PlanPeriodIndex();
    const backup = PlanningBackupService();
    final indexed = <String, TaskRow>{};
    final inserts = <PlanEventsCompanion>[];
    for (final data in events) {
      final id = data['task_id']! as String;
      final row = indexed[id] ??= await (_db.select(
        _db.tasks,
      )..where((t) => t.id.equals(id))).getSingle();
      final PlanEvent event = backup.parseEvent(
        data,
        LocalTaskRepository.taskFromRow(row),
        periods: periods,
      );
      inserts.add(PlanningJournal.insert(event));
    }
    if (inserts.isNotEmpty) {
      await _db.batch((batch) => batch.insertAll(_db.planEvents, inserts));
    }
  }
}
