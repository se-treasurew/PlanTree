part of 'local_planning_repository.dart';

extension _PlanningBatchStorage on LocalPlanningRepository {
  static const _changes = PlanChangeService();
  static const _history = PlanHistoryService();

  Future<LongTermGoal> _readGoal(String id) async => _goal(
    await (_db.select(
      _db.longTermGoals,
    )..where((g) => g.id.equals(id))).getSingle(),
  );

  Future<PlanReceipt?> _applyBatch(
    PlanBatch plan,
    List<ScheduleOverlapApproval> approvals,
  ) async {
    final prior = await (_db.select(
      _db.planningBatches,
    )..where((b) => b.id.equals(plan.id))).getSingleOrNull();
    if (prior != null) return null;
    final latest = await _snapshot();
    final now = _clock();
    final updates = _changes.prepare(plan, latest, now);
    final goal = latest.goals[plan.impact.root.goalId];
    await _db
        .into(_db.planningBatches)
        .insert(
          PlanningBatchesCompanion.insert(
            id: plan.id,
            action: plan.action.name,
            rootKey: plan.impact.key,
            occurredAt: now.millisecondsSinceEpoch,
          ),
        );
    LongTermGoal? goalAfter;
    if (goal != null) {
      final action = switch (plan.action) {
        PlanAction.complete => GoalAction.complete,
        PlanAction.reopen => GoalAction.reopen,
        PlanAction.archive => GoalAction.archive,
        PlanAction.unarchive => GoalAction.unarchive,
        _ => throw const DomainValidationException('长期目标操作无效。'),
      };
      await changeGoal(goal, action);
      goalAfter = await _readGoal(goal.id);
    }
    final committed = await _storeChanges(
      latest,
      updates,
      plan.id,
      now,
      approvals,
    );
    return PlanReceipt(
      operationId: plan.id,
      rootKey: plan.impact.key,
      goalBefore: goal,
      goalAfter: goalAfter,
      changes: committed,
    );
  }

  Future<PlanReceipt?> _undoBatch(
    PlanReceipt receipt,
    List<ScheduleOverlapApproval> approvals,
  ) async {
    final prior =
        await (_db.select(_db.planningBatches)..where(
              (b) =>
                  b.id.equals(receipt.operationId) &
                  b.rootKey.equals(receipt.rootKey),
            ))
            .getSingleOrNull();
    if (prior == null) throw const DomainValidationException('找不到本次操作。');
    final previous = await (_db.select(
      _db.planningBatches,
    )..where((b) => b.undoOf.equals(receipt.operationId))).getSingleOrNull();
    if (previous != null) return null;
    final redo = prior.action == 'undo';
    final latest = await _snapshot();
    if (receipt.scope case final scope?) {
      const PlanningEditService().check(scope, latest);
    }
    final now = _clock();
    final updates = _changes.compensate(receipt, latest, now);
    LongTermGoal? goalBefore;
    LongTermGoal? goalAfter;
    if (receipt.goalBefore case final original?) {
      final active = latest.goals[original.id];
      if (active == null || !active.sameVersion(receipt.goalAfter)) {
        throw const DomainValidationException('长期目标已变化，未撤销任何内容。');
      }
      goalBefore = active;
      final goalVersion = _nextTime(active, now.millisecondsSinceEpoch);
      await (_db.update(
        _db.longTermGoals,
      )..where((g) => g.id.equals(original.id))).write(
        LongTermGoalsCompanion(
          title: Value(original.title),
          note: Value(original.note),
          colorKey: Value(original.color?.key),
          status: Value(original.isDone ? 1 : 0),
          completedAt: Value(original.completedAtUtcMs),
          archivedAt: Value(original.archivedAtUtcMs),
          updatedAt: Value(goalVersion),
        ),
      );
      goalAfter = await _readGoal(original.id);
    }
    final id = LocalPlanningRepository._uuid.v7();
    await _db
        .into(_db.planningBatches)
        .insert(
          PlanningBatchesCompanion.insert(
            id: id,
            action: redo ? 'redo' : 'undo',
            rootKey: receipt.rootKey,
            occurredAt: now.millisecondsSinceEpoch,
            undoOf: Value(receipt.operationId),
          ),
        );
    final committed = await _storeChanges(
      latest,
      updates,
      id,
      now,
      approvals,
      undo: !redo,
    );
    return PlanReceipt(
      operationId: id,
      rootKey: receipt.rootKey,
      goalBefore: goalBefore,
      goalAfter: goalAfter,
      changes: committed,
      scope: receipt.scope?.updated(committed),
    );
  }

  /// Read the original path from the preview's validated transaction snapshot.
  /// Compute all destinations together so a parent's move never rewrites its
  /// child's historical path. Only changed rows get a revision.
  Future<List<TaskChange>> _storeChanges(
    PlanningSnapshot latest,
    List<TaskChange> changes,
    String operation,
    DateTime now,
    List<ScheduleOverlapApproval> approvals, {
    bool undo = false,
  }) async {
    if (changes.isEmpty) return const [];
    final updated = {for (final c in changes) c.after.id: c.after};
    final destination = PlanningSnapshot(
      tasks: {...latest.tasks, ...updated}.values,
      goals: latest.goals.values,
      today: latest.today,
    );
    final committed = <TaskChange>[];
    await _db.batch((batch) {
      for (final change in changes) {
        final before = change.before;
        final after = change.after;
        if (before.sortOrder != after.sortOrder &&
            before.copyWith(
                  sortOrder: after.sortOrder,
                  updatedAtUtcMs: after.updatedAtUtcMs,
                ) ==
                after) {
          // Sort weights are not planning events, including undo and redo.
          batch.update(
            _db.tasks,
            TasksCompanion(
              sortOrder: Value(after.sortOrder),
              updatedAt: Value(after.updatedAtUtcMs),
            ),
            where: (t) => t.id.equals(before.id),
          );
          committed.add(change);
          continue;
        }
        final event = _history.revision(
          id: LocalPlanningRepository._uuid.v7(),
          operationId: operation,
          before: before,
          after: after,
          now: now,
          path: latest.pathFor(before),
          nextPath: destination.pathFor(after),
          action: undo ? 'undo' : null,
        );
        batch.insert(_db.planEvents, PlanningJournal.insert(event));
        batch.update(
          _db.tasks,
          TasksCompanion(
            title: Value(after.title),
            note: Value(after.note),
            colorKey: Value(after.color?.key),
            status: Value(after.status.dbValue),
            completedAt: Value(after.completedAtUtcMs),
            archivedAt: Value(after.archivedAtUtcMs),
            parentId: Value(after.parentId),
            goalId: Value(after.goalId),
            periodKey: Value(after.periodKey),
            sortOrder: Value(after.sortOrder),
            deferCount: Value(after.deferCount),
            notifiedAt: Value(after.notifiedAtUtcMs),
            updatedAt: Value(after.updatedAtUtcMs),
            planRevisionId: Value(event.id),
          ),
          where: (t) => t.id.equals(before.id),
        );
        committed.add((
          before: before,
          after: after.copyWith(planRevisionId: event.id),
        ));
      }
    });
    // Compare against the FINAL schedule, including other members of this
    // batch. An unapproved overlap rolls the entire transaction back.
    for (final change in committed) {
      final before = change.before;
      final after = change.after;
      if (after.isScheduled &&
          !after.isCancelled &&
          (before.isCancelled || after.periodKey != before.periodKey)) {
        await _tasks.validateScheduleOverlap(
          after,
          null,
          batchApprovals: approvals,
        );
      }
    }
    return committed;
  }
}
