part of 'planning_drafts.dart';

extension _DraftWriter on PlanningDrafts {
  Future<void> _apply(
    List<SyncJson> items,
    List<ScheduleOverlapApproval> approvals,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final operation = const Uuid().v7();
    final schedule = <TaskItem>[];
    // A user-confirmed deletion must detach the *current* direct children.
    // Never apply stale detachments to children moved elsewhere meanwhile.
    final deletion = items
        .where((e) => asObject(e['after'])['deleted_at'] != null)
        .firstOrNull;
    for (final item in deletion == null ? items : [deletion]) {
      final target = asObject(item['after']);
      final fields = (item['fields']! as List<Object?>).cast<String>();
      final id = item['id'] as String? ?? '';
      if (item['type'] == preferencesEntity) {
        await _preferences(target, fields);
        continue;
      }
      if (item['type'] == 'goal') {
        await _goal(id, target, fields, now);
        continue;
      }
      final active = await tasks.getById(id);
      if (deletion != null) {
        await tasks.softDeleteTask(id);
        continue;
      }
      if (active == null && item['before'] != null) {
        throw const DomainValidationException('原任务已不存在，请核对旧备份。');
      }
      if (active != null && active.createdAtUtcMs != target['created_at']) {
        throw const DomainValidationException('任务身份发生变化，已保留草稿。');
      }
      if (active != null && fields.isEmpty) {
        if (active.title == target['title'] &&
            active.periodKey == target['period_key']) {
          continue;
        }
        throw const DomainValidationException('当前已有同一任务，请核对内容后保留当前版本。');
      }
      // Decode a local snapshot, not the optimistic revision or its notification.
      final desired = LocalTaskRepository.taskFromRow(
        db.tasks.map({
          ...target,
          'server_version': 0,
          'sync_dirty': 1,
          'notified_at': null,
        }),
      );
      final period = fields.contains('period');
      final changeTime = fields.contains('schedule');
      final move = fields.contains('parent_id');
      final nextTime = active == null || active.updatedAtUtcMs < now
          ? now
          : active.updatedAtUtcMs + 1;
      final defer =
          active != null &&
          period &&
          active.isTodo &&
          desired.periodKey.compareTo(active.periodKey) > 0 &&
          ((item['event'] as SyncJson?)?['action'] == 'defer' ||
              item['legacy_defer'] == true);
      final status = fields.contains('status')
          ? desired.status
          : active?.status;
      final result = active == null
          ? desired.copyWith(updatedAtUtcMs: nextTime, planRevisionId: null)
          : active.copyWith(
              title: fields.contains('title') ? desired.title : active.title,
              note: fields.contains('note') ? desired.note : active.note,
              color: fields.contains('color_key')
                  ? desired.color
                  : active.color,
              parentId: move ? desired.parentId : active.parentId,
              goalId: move ? desired.goalId : active.goalId,
              periodKey: period ? desired.periodKey : active.periodKey,
              deferCount: active.deferCount + (defer ? 1 : 0),
              sortOrder: fields.contains('sort_order')
                  ? desired.sortOrder
                  : active.sortOrder,
              startMinute: changeTime
                  ? desired.startMinute
                  : active.startMinute,
              endMinute: changeTime ? desired.endMinute : active.endMinute,
              remindOffsetMinutes: changeTime
                  ? desired.remindOffsetMinutes
                  : active.remindOffsetMinutes,
              status: status,
              completedAtUtcMs: status == TaskStatus.done
                  ? active.completedAtUtcMs ?? now
                  : null,
              archivedAtUtcMs: fields.contains('archived_at')
                  ? desired.archivedAtUtcMs
                  : active.archivedAtUtcMs,
              updatedAtUtcMs: nextTime,
            );
      final next =
          active == null ||
              active.periodKey != result.periodKey ||
              active.startMinute != result.startMinute ||
              active.remindOffsetMinutes != result.remindOffsetMinutes
          ? result.copyWith(notifiedAtUtcMs: null)
          : result;
      const rules = TaskLifecycleService();
      rules.validatePeriodKey(next.periodKey, next.granularity);
      rules.validateSchedule(
        granularity: next.granularity,
        startMinute: next.startMinute,
        endMinute: next.endMinute,
        remindOffsetMinutes: next.remindOffsetMinutes,
      );
      if (next.parentId case final parentId?) {
        final parent = await tasks.getById(parentId);
        if (parent == null ||
            parent.granularity.dbValue <= next.granularity.dbValue) {
          throw const InvalidParentRelationException('上级不存在或粒度不合适。');
        }
      }
      if (active != null &&
          active.copyWith(updatedAtUtcMs: next.updatedAtUtcMs) == next) {
        continue;
      }
      if (active == null &&
          (next.originalPeriodKey != next.periodKey ||
              next.deferCount != 0 ||
              !next.isTodo)) {
        throw const DomainValidationException('请先恢复旧任务的创建记录。');
      }
      await db
          .into(db.tasks)
          .insertOnConflictUpdate(LocalTaskRepository.taskToInsert(next));
      await PlanningJournal(db).append(active, next, operationId: operation);
      if (active == null || !active.hasSameSchedulingState(next)) {
        schedule.add(next);
      }
    }
    for (final t in schedule) {
      await tasks.validateScheduleOverlap(t, null, batchApprovals: approvals);
    }
  }

  Future<void> _goal(
    String id,
    SyncJson data,
    List<String> fields,
    int now,
  ) async {
    final repo = LocalPlanningRepository(db);
    final existing = (await repo.load()).goals[id];
    if (data['deleted_at'] != null) {
      if (existing != null) await repo.changeGoal(existing, GoalAction.delete);
      return;
    }
    if (existing == null) {
      await db
          .into(db.longTermGoals)
          .insert(
            LongTermGoalsCompanion.insert(
              id: id,
              title: data['title']! as String,
              note: Value(data['note'] as String?),
              colorKey: Value(data['color_key'] as String?),
              sortOrder: Value((data['sort_order']! as num).toDouble()),
              createdAt: data['created_at']! as int,
              updatedAt: now,
            ),
          );
      return;
    }
    await (db.update(db.longTermGoals)..where((g) => g.id.equals(id))).write(
      LongTermGoalsCompanion(
        title: fields.contains('title')
            ? Value(data['title']! as String)
            : const Value.absent(),
        note: fields.contains('note')
            ? Value(data['note'] as String?)
            : const Value.absent(),
        colorKey: fields.contains('color_key')
            ? Value(data['color_key'] as String?)
            : const Value.absent(),
        status: fields.contains('status')
            ? Value(data['status']! as int)
            : const Value.absent(),
        completedAt: fields.contains('status')
            ? Value(data['completed_at'] as int?)
            : const Value.absent(),
        archivedAt: fields.contains('archived_at')
            ? Value(data['archived_at'] as int?)
            : const Value.absent(),
        updatedAt: Value(
          now > existing.updatedAtUtcMs ? now : existing.updatedAtUtcMs + 1,
        ),
      ),
    );
  }

  Future<void> _preferences(SyncJson target, List<String> fields) async {
    final prefs = await _currentPreferences();
    final projected = {...prefs};
    for (final field in fields.isEmpty ? preferenceFieldGroups.keys : fields) {
      for (final name in preferenceFieldGroups[field]!) {
        projected[name] = target[name];
      }
    }
    if (!preferenceFieldGroups['views']!.any((key) => projected[key] == true)) {
      throw const DomainValidationException('必须保留至少一个日历视图。');
    }
    final keys =
        projected.keys.where((key) => projected[key] != prefs[key]).toList()
          ..sort(
            (a, b) =>
                (projected[b] == true ? 1 : 0) - (projected[a] == true ? 1 : 0),
          );
    for (final key in keys) {
      final value = projected[key];
      await db
          .into(db.appSettingsEntries)
          .insert(
            AppSettingsEntriesCompanion.insert(
              key: key,
              value: value is bool ? (value ? 1 : 0) : value! as int,
            ),
            mode: InsertMode.insertOrReplace,
          );
    }
  }
}
