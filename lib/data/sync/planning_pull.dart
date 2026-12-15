part of 'planning_sync.dart';

extension _PlanningPull on PlanningSync {
  Future<void> _pull({
    bool reset = false,
    SyncJson? confirmed,
    SyncJson? confirmedPreferences,
    SyncJson? rejected,
    SyncJson? retry,
    int minSequence = 0,
    String? expectedEpoch,
  }) async {
    final start = await position();
    var cursor = reset ? const SyncPosition(null, 0) : start;
    final commits = <SyncJson>[];
    while (true) {
      final body = await remote.pull(cursor.epoch, cursor.sequence);
      if (body['protocol_version'] != 2 ||
          body['long_term_goals'] != true ||
          body['plan_history'] != true ||
          body['task_colors'] != true) {
        throw const SyncRemoteException('planning_unavailable');
      }
      final page = SyncPullPage.read(body, cursor);
      if ((cursor.epoch != null && cursor.epoch != page.epoch) ||
          (expectedEpoch != null && expectedEpoch != page.epoch)) {
        throw const SyncRemoteException('sync_reset_required');
      }
      var seq = cursor.sequence;
      for (final commit in page.commits) {
        if (commit['seq'] != ++seq) throw const FormatException('计划同步记录不连续。');
        commits.add(commit);
      }
      if (seq != page.sequence) throw const FormatException('计划同步游标不匹配。');
      cursor = SyncPosition(page.epoch, page.sequence);
      if (!page.hasMore) break;
    }
    if (cursor.sequence < minSequence || (retry != null && commits.isEmpty)) {
      throw const FormatException('同步提交尚未完整返回。');
    }
    if (confirmed != null) _checkCommit(confirmed, commits);
    if (!reset &&
        commits.isEmpty &&
        start.epoch != null &&
        confirmed == null &&
        rejected == null) {
      return;
    }
    await _apply(() async {
      final dbPosition = await position();
      final expected = confirmed ?? rejected ?? retry;
      if (start.sequence != dbPosition.sequence ||
          start.epoch != dbPosition.epoch ||
          !reset &&
              await _meta(PlanningSync._flight) !=
                  (expected == null ? null : jsonEncode(expected))) {
        throw const SyncRemoteException('sync_cursor_changed');
      }
      final affected = <_Key>{};
      final events = <SyncJson>[];
      final oldTasks = <String, TaskRow>{};
      final pending = await (_db.select(
        _db.syncOutbox,
      )..where((t) => t.entityType.isIn(['task', 'goal']))).get();
      for (final row in pending) {
        affected.add((row.entityType, row.entityId));
      }
      // Pending events are projected again after remote changes have been
      // validated. A single statement also removes chains with local parents.
      if (pending.isNotEmpty) {
        await _db.customStatement("""
          DELETE FROM plan_events WHERE id IN (
            SELECT json_extract(payload,'\$.event.id') FROM sync_outbox WHERE entity_type='task'
          )
        """);
      }
      if (confirmedPreferences != null) {
        final id = (confirmed!['revisions']! as List<Object?>).single! as int;
        final sent =
            await (_db.select(_db.syncOutbox)..where(
                  (r) =>
                      r.revision.equals(id) &
                      r.entityType.equals(preferencesEntity),
                ))
                .getSingle();
        await _legacy.advanceDependentEdits(sent, confirmedPreferences);
        // A stale preference may lose without creating a server commit.
        await _projection.remember(
          preferencesEntity,
          preferencesEntity,
          confirmedPreferences,
        );
        await _set(
          'prefs_version',
          confirmedPreferences['server_version'].toString(),
        );
      }
      if (confirmed != null || rejected != null) {
        await _consume((confirmed ?? rejected)!, rejected: rejected != null);
      }
      await _remove(PlanningSync._flight);
      if (reset) {
        for (final row in await _db.select(_db.tasks).get()) {
          oldTasks[row.id] = row;
        }
        await _db.delete(_db.planEvents).go();
        await _db
            .update(_db.tasks)
            .write(
              const TasksCompanion(parentId: Value(null), goalId: Value(null)),
            );
        await _db.delete(_db.tasks).go();
        await _db.delete(_db.longTermGoals).go();
        await _db.delete(_db.syncShadows).go();
        await _remove('prefs_version');
        await _remove('planning_rebuild');
        await _db
            .update(_db.syncOutbox)
            .write(const SyncOutboxCompanion(baseVersion: Value(0)));
      }
      var prefs = reset || rejected != null || confirmedPreferences != null;
      for (final c in commits) {
        await _remember(c, affected, events);
        if (c['preferences'] != null) {
          final p = asObject(c['preferences']);
          await _projection.remember(preferencesEntity, preferencesEntity, p);
          await _set('prefs_version', p['server_version'].toString());
          prefs = true;
        }
        for (final f in readObjects(c['conflicts'])) {
          await _projection.rememberConflict(f);
        }
      }
      final effective = <_Key, SyncJson?>{};
      for (final key in affected) {
        effective[key] = await _projection.shadow(key.$1, key.$2);
      }
      final dirty = await _rebase(effective, events, reset: reset);
      await _materialize(effective, events, dirty, oldTasks);
      if (prefs) await _projection.rebuildPreferences();
      await _set('sync_epoch', cursor.epoch!);
      await _set('last_pulled_seq', cursor.sequence.toString());
    });
  }

  void _checkCommit(SyncJson batch, List<SyncJson> commits) {
    final request = asObject(batch['request']);
    final seq = (request['base_seq']! as int) + 1;
    for (final key in ['tasks', 'goals']) {
      final changes = readObjects(request[key]);
      if (changes.isEmpty) continue;
      if (commits.isEmpty || commits.first['seq'] != seq) {
        throw const FormatException('缺少已经确认的计划提交。');
      }
      final indexed = {
        for (final row in readObjects(commits.first[key])) row['id']: row,
      };
      for (final row in changes) {
        final r = indexed[row['id']];
        if (r == null ||
            r['plan_revision_id'] != row['plan_revision_id'] ||
            r['last_modified_by'] != deviceId) {
          throw const FormatException('计划回执与服务端记录不一致。');
        }
      }
    }
  }

  Future<void> _remember(
    SyncJson commit,
    Set<_Key> affected,
    List<SyncJson> events,
  ) async {
    final revisions = readObjects(commit['plan_events']);
    final byId = {for (final e in revisions) e['id']: e};
    if (byId.length != revisions.length) throw const FormatException('计划修订重复。');
    for (final type in ['goal', 'task']) {
      final ids = <String>{};
      for (final state in readObjects(commit['${type}s'])) {
        final id = state['id']! as String;
        final old = await _projection.shadow(type, id);
        if (!ids.add(id) ||
            state['server_seq'] != commit['seq'] ||
            (state['server_version']! as int) <=
                (old?['server_version'] as int? ?? 0)) {
          throw const FormatException('服务端计划版本不连续。');
        }
        if (type == taskEntity &&
            old?['plan_revision_id'] != null &&
            state['plan_revision_id'] == old?['plan_revision_id'] &&
            PlanningSync._rules
                .fields(old, state, goal: false)
                .any((f) => f != 'sort_order')) {
          throw const FormatException('任务变化缺少对应的计划修订。');
        }
        if (type == taskEntity &&
            state['plan_revision_id'] != old?['plan_revision_id']) {
          final e = byId.remove(state['plan_revision_id']);
          if (e == null ||
              e['task_id'] != id ||
              e['previous_id'] != old?['plan_revision_id'] ||
              e['to_period'] != state['period_key'] ||
              e['after_status'] != state['status'] ||
              e['after_archived_at'] != state['archived_at'] ||
              !_sameSchedule(e['after_schedule'], state) ||
              !_sameSchedule(e['before_schedule'], old ?? state) ||
              (e['after_title'] ?? e['title']) != state['title'] ||
              (old != null &&
                  (e['from_period'] != old['period_key'] ||
                      e['before_status'] != old['status'] ||
                      e['before_archived_at'] != old['archived_at'] ||
                      e['title'] != old['title']))) {
            throw const FormatException('服务端任务与计划修订不一致。');
          }
          events.add(e);
        }
        await _projection.remember(type, id, state);
        affected.add((type, id));
      }
    }
    if (byId.isNotEmpty) throw const FormatException('计划事件没有对应任务。');
  }

  bool _sameSchedule(Object? schedule, SyncJson state) =>
      schedule is SyncJson &&
      const [
        'start_minute',
        'end_minute',
        'remind_offset_minutes',
      ].every((key) => schedule[key] == state[key]);
}
