part of 'planning_sync.dart';

extension _PlanningRebase on PlanningSync {
  Future<Set<_Key>> _rebase(
    Map<_Key, SyncJson?> effective,
    List<SyncJson> events, {
    required bool reset,
  }) async {
    final dirty = <_Key>{};
    final ordered = <String, List<_Intention>>{};
    final accepted = reset
        ? {for (final event in events) event['id']}
        : const <Object?>{};
    for (final r
        in await (_db.select(_db.syncOutbox)
              ..where((t) => t.entityType.isIn(['task', 'goal']))
              ..orderBy([(t) => OrderingTerm.asc(t.revision)]))
            .get()) {
      final entry = _Intention(r);
      ordered.putIfAbsent(entry.operation, () => []).add(entry);
    }
    final blocked = <_Key>{};
    for (final group in ordered.entries) {
      final changes = group.value;
      // A restored snapshot can already contain a batch whose reply was
      // lost. Replay of its revisions must not create another deferral.
      final journaled = changes.where((e) => e.event != null).toList();
      if (journaled.isNotEmpty &&
          journaled.every((e) => accepted.contains(e.event!['id']))) {
        await _deleteGroup(changes);
        continue;
      }
      // A parent deletion includes detachments for the children this
      // device saw. A later move or delete already satisfied that part.
      // Keep the new relationship, and let the server detach unseen children.
      final deleted = changes
          .where((edit) => edit.after['deleted_at'] != null)
          .firstOrNull;
      if (deleted != null) {
        final column = deleted.goal ? 'goal_id' : 'parent_id';
        final obsolete = changes.where((edit) {
          final current = effective[edit.key];
          return edit.event?['action'] == 'reparent' &&
              edit.before?[column] == deleted.key.$2 &&
              edit.after['parent_id'] == null &&
              edit.after['goal_id'] == null &&
              (current?[column] != deleted.key.$2 ||
                  current?['deleted_at'] != null);
        }).toList();
        if (obsolete.isNotEmpty) {
          await _deleteGroup(obsolete);
          final skipped = obsolete.toSet();
          changes.removeWhere(skipped.contains);
        }
      }
      final proposed = <_Key, SyncJson>{};
      for (final edit in changes) {
        if (blocked.contains(edit.key)) break;
        final current = effective[edit.key];
        final next = PlanningSync._rules.rebase(
          before: edit.before,
          after: edit.after,
          current: current,
          goal: edit.goal,
          fields: edit.fields,
          undo: edit.event?['action'] == 'undo',
        );
        if (next == null) break;
        if (!edit.goal && edit.event == null) {
          next['plan_revision_id'] = current?['plan_revision_id'];
        }
        proposed[edit.key] = next;
      }
      if (proposed.length != changes.length ||
          !await _attachmentsValid(proposed, effective, changes)) {
        await _draft(
          group.key,
          changes.map((e) => e.draft()).toList(),
          'conflict',
        );
        blocked.addAll(changes.map((e) => e.key));
        await _deleteGroup(changes);
        continue;
      }
      for (final entry in changes) {
        final current = effective[entry.key];
        final next = proposed[entry.key]!;
        final original = entry.event;
        final event = original == null ? null : _link(original, current, next);
        if (event != null) events.add(event);
        final data = <String, Object?>{
          'operation': entry.operation,
          'before': current,
          'after': next,
          'event': ?event,
        };
        await (_db.update(
          _db.syncOutbox,
        )..where((t) => t.revision.equals(entry.row.revision))).write(
          SyncOutboxCompanion(
            payload: Value(jsonEncode(data)),
            baseVersion: Value(current?['server_version'] as int? ?? 0),
          ),
        );
        effective[entry.key] = next;
        dirty.add(entry.key);
      }
    }
    return dirty;
  }

  Future<void> _deleteGroup(List<_Intention> entries) => (_db.delete(
    _db.syncOutbox,
  )..where((t) => t.revision.isIn(entries.map((e) => e.row.revision)))).go();

  Future<bool> _attachmentsValid(
    Map<_Key, SyncJson> proposed,
    Map<_Key, SyncJson?> effective,
    List<_Intention> changes,
  ) async {
    for (final entry in changes) {
      if (entry.goal) continue;
      var next = proposed[entry.key]!;
      if (next['deleted_at'] != null) continue;
      final moving = entry.before == null || entry.fields.contains('parent_id');
      for (var depth = 0; depth < 5; depth++) {
        final parent = next['parent_id'] as String?;
        final goal = next['goal_id'] as String?;
        if (parent == null && goal == null) break;
        final key = (parent == null ? 'goal' : 'task', parent ?? goal!);
        final target =
            proposed[key] ??
            (effective.containsKey(key)
                ? effective[key]
                : await _projection.shadow(key.$1, key.$2));
        if (target == null ||
            target['deleted_at'] != null ||
            (moving && target['archived_at'] != null)) {
          return false;
        }
        if (goal != null) break;
        if ((target['granularity']! as int) <= (next['granularity']! as int)) {
          return false;
        }
        next = target;
      }
    }
    return true;
  }

  SyncJson _link(SyncJson event, SyncJson? previous, SyncJson next) {
    final before = previous ?? next;
    SyncJson time(SyncJson task) => {
      for (final key in ['start_minute', 'end_minute', 'remind_offset_minutes'])
        key: task[key],
    };
    return {
      ...event,
      'previous_id': previous?['plan_revision_id'],
      'title': before['title'],
      'after_title': before['title'] == next['title'] ? null : next['title'],
      'from_period': before['period_key'],
      'to_period': next['period_key'],
      'before_status': before['status'],
      'after_status': next['status'],
      'before_schedule': time(before),
      'after_schedule': time(next),
      'before_archived_at': before['archived_at'],
      'after_archived_at': next['archived_at'],
    };
  }
}
