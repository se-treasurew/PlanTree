import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/repositories/sync_backend.dart';
import '../local/app_database.dart';
import 'sync_record.dart';

/// Projects the last known server value and outstanding local edits.
class SyncProjection {
  const SyncProjection(this._db);

  final AppDatabase _db;

  Future<SyncJson?> shadow(String type, String id) async {
    final SyncShadowRow? row =
        await (_db.select(_db.syncShadows)..where(
              ($SyncShadowsTable t) =>
                  t.entityType.equals(type) & t.entityId.equals(id),
            ))
            .getSingleOrNull();
    return row == null ? null : decodeObject(row.payload);
  }

  Future<void> remember(String type, String id, SyncJson record) async {
    final SyncJson? previous = await shadow(type, id);
    if (previous != null &&
        (previous['server_version']! as int) >=
            (record['server_version']! as int)) {
      return;
    }
    final SyncJson snapshot = <String, Object?>{...record}
      ..remove('resolution')
      ..remove('conflicts');
    await _db
        .into(_db.syncShadows)
        .insertOnConflictUpdate(
          SyncShadowsCompanion.insert(
            entityType: type,
            entityId: id,
            payload: jsonEncode(snapshot),
          ),
        );
  }

  Future<void> rebuildTasks(
    Set<String> affected, {
    Map<String, TaskRow> previous = const <String, TaskRow>{},
  }) async {
    if (affected.isEmpty) {
      return;
    }
    final Map<String, SyncJson?> effective = <String, SyncJson?>{};
    final Map<String, bool> dirty = <String, bool>{};
    final Set<String> children = await _directChildren(affected);
    final Set<String> ids = <String>{...affected, ...children};
    for (final String id in ids) {
      final List<SyncOutboxRow> drafts =
          await (_db.select(_db.syncOutbox)
                ..where(
                  ($SyncOutboxTable t) =>
                      t.entityType.equals(taskEntity) & t.entityId.equals(id),
                )
                ..orderBy(<OrderingTerm Function($SyncOutboxTable)>[
                  ($SyncOutboxTable t) => OrderingTerm.asc(t.revision),
                ]))
              .get();
      SyncJson? snapshot = await shadow(taskEntity, id);
      for (final SyncOutboxRow edit in drafts) {
        snapshot = mergeTask(snapshot, edit);
      }
      effective[id] = snapshot;
      dirty[id] = drafts.isNotEmpty;
    }

    final List<SyncJson> ordered =
        effective.values.whereType<SyncJson>().toList()
          ..sort(_compareTaskOrder);
    for (final SyncJson task in ordered) {
      final String id = task['id']! as String;
      final String? parentId = task['parent_id'] as String?;
      SyncJson display = task;
      if (parentId != null && !await _validParent(task, parentId, effective)) {
        // The server can acknowledge a row before a newer parent is pulled.
        // Keep the unmodified shadow for reconstruction on pull.
        display = <String, Object?>{...task, 'parent_id': null};
      }
      final TaskRow? previousRow = previous[id] ?? await _task(id);
      await _db
          .into(_db.tasks)
          .insertOnConflictUpdate(
            toTaskCompanion(display, previousRow, dirty: dirty[id] ?? false),
          );
    }

    final List<TaskRow> dropped = <TaskRow>[];
    for (final MapEntry<String, SyncJson?> entry in effective.entries) {
      if (entry.value == null) {
        final TaskRow? row = await _task(entry.key);
        if (row != null) {
          dropped.add(row);
        }
      }
    }
    dropped.sort(
      (TaskRow a, TaskRow b) => a.granularity.compareTo(b.granularity),
    );
    for (final TaskRow row in dropped) {
      await (_db.delete(
        _db.tasks,
      )..where(($TasksTable t) => t.id.equals(row.id))).go();
    }
  }

  Future<void> rebuildPreferences() async {
    final SyncJson? authority = await shadow(
      preferencesEntity,
      preferencesEntity,
    );
    SyncJson preferences = authority == null
        ? defaultSyncedPreferences
        : asObject(authority['prefs']);
    final List<SyncOutboxRow> drafts =
        await (_db.select(_db.syncOutbox)
              ..where(
                ($SyncOutboxTable t) => t.entityType.equals(preferencesEntity),
              )
              ..orderBy(<OrderingTerm Function($SyncOutboxTable)>[
                ($SyncOutboxTable t) => OrderingTerm.asc(t.revision),
              ]))
            .get();
    for (final SyncOutboxRow draft in drafts) {
      preferences = mergePreferences(preferences, draft);
    }
    for (final String key in defaultSyncedPreferences.keys) {
      final Object? value = preferences[key];
      await _db
          .into(_db.appSettingsEntries)
          .insertOnConflictUpdate(
            AppSettingsEntriesCompanion.insert(
              key: key,
              value: value is bool ? (value ? 1 : 0) : value! as int,
            ),
          );
    }
  }

  Future<void> rememberConflict(SyncJson conflict) async {
    await _db
        .into(_db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            id: conflict['id']! as String,
            taskId: Value<String?>(conflict['task_id'] as String?),
            fieldName: conflict['field_name']! as String,
            localValue: Value<String?>(conflict['losing_value'] as String?),
            remoteValue: Value<String?>(conflict['winning_value'] as String?),
            createdAt: conflict['created_at']! as int,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  Future<TaskRow?> _task(String id) => (_db.select(
    _db.tasks,
  )..where(($TasksTable t) => t.id.equals(id))).getSingleOrNull();

  Future<bool> _validParent(
    SyncJson child,
    String parentId,
    Map<String, SyncJson?> effective,
  ) async {
    final int childGranularity = child['granularity']! as int;
    final bool isHistoricalChild = child['deleted_at'] != null;
    if (effective.containsKey(parentId)) {
      final SyncJson? parent = effective[parentId];
      return parent != null &&
          (parent['granularity']! as int) > childGranularity &&
          (isHistoricalChild || parent['deleted_at'] == null);
    }
    final TaskRow? parent = await _task(parentId);
    return parent != null &&
        parent.granularity > childGranularity &&
        (isHistoricalChild || parent.deletedAt == null);
  }

  Future<Set<String>> _directChildren(Set<String> parents) async {
    final Set<String> ids = <String>{};
    final List<String> ordered = parents.toList(growable: false);
    for (int offset = 0; offset < ordered.length; offset += 250) {
      final List<String> page = ordered.skip(offset).take(250).toList();
      final String values = List<String>.filled(page.length, '?').join(', ');
      // A child can be temporarily detached while its authoritative parent
      // has not reached Pull yet. Find both rendered and retained links.
      final List<QueryRow> children = await _db
          .customSelect(
            '''
          SELECT id FROM tasks WHERE parent_id IN ($values)
          UNION SELECT entity_id AS id FROM sync_shadows
            WHERE entity_type = 'task' AND json_extract(payload, '\$.parent_id') IN ($values)
          UNION SELECT entity_id AS id FROM sync_outbox
            WHERE entity_type = 'task' AND json_extract(payload, '\$.parent_id') IN ($values)
        ''',
            variables: <Variable<Object>>[
              ...page.map(Variable<String>.new),
              ...page.map(Variable<String>.new),
              ...page.map(Variable<String>.new),
            ],
          )
          .get();
      ids.addAll(children.map((QueryRow child) => child.read<String>('id')));
    }
    return ids;
  }
}

int _compareTaskOrder(SyncJson left, SyncJson right) {
  final int granularity = (right['granularity']! as int).compareTo(
    left['granularity']! as int,
  );
  return granularity != 0
      ? granularity
      : (left['id']! as String).compareTo(right['id']! as String);
}
