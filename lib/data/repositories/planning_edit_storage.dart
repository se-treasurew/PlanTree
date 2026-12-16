part of 'local_planning_repository.dart';

extension _PlanningEditStorage on LocalPlanningRepository {
  static const _editor = PlanningEditService();

  Future<PlanReceipt?> _applyEdit(
    PlanningEdit edit,
    List<ScheduleOverlapApproval> approvals,
  ) async {
    final prior = await (_db.select(
      _db.planningBatches,
    )..where((b) => b.id.equals(edit.id))).getSingleOrNull();
    if (prior != null) return null;
    final latest = await _snapshot();
    final preview = _editor.preview(edit, currentOrder: latest);
    final now = _clock();
    final changes = _editor.prepare(preview, latest, now);
    final root =
        'task:${edit.kind == EditKind.order ? preview.ranks.keys.first : changes.first.after.id}';
    await _db
        .into(_db.planningBatches)
        .insert(
          PlanningBatchesCompanion.insert(
            id: edit.id,
            rootKey: root,
            action: edit.kind.name,
            occurredAt: now.millisecondsSinceEpoch,
          ),
        );
    final committed = await _storeChanges(
      latest,
      changes,
      edit.id,
      now,
      approvals,
    );
    return PlanReceipt(
      operationId: edit.id,
      rootKey: root,
      goalBefore: null,
      goalAfter: null,
      changes: committed,
      scope: preview.scope.updated(committed),
    );
  }

  Future<PlanReceipt> _editGoal(LongTermGoal goal, EditContent content) async {
    final next = await saveGoal(
      previous: goal,
      title: content.title,
      note: content.note,
      color: content.color,
    );
    final id = LocalPlanningRepository._uuid.v7();
    final root = 'goal:${goal.id}';
    await _db
        .into(_db.planningBatches)
        .insert(
          PlanningBatchesCompanion.insert(
            id: id,
            rootKey: root,
            action: EditKind.content.name,
            occurredAt: next.updatedAtUtcMs,
          ),
        );
    return PlanReceipt(
      operationId: id,
      rootKey: root,
      goalBefore: goal,
      goalAfter: next,
      changes: const [],
    );
  }
}
