import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/repositories/sync_backend.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import 'sync_projection.dart';
import 'sync_record.dart';

class DriftSyncBackend implements LocalSyncBackend {
  DriftSyncBackend(this._db) : _projection = SyncProjection(_db);

  static const String _accountKey = 'account_id';
  static const String _remoteKey = 'applying_remote';
  static const String _epochKey = 'sync_epoch';
  static const String _sequenceKey = 'last_pulled_seq';
  static const String _preferencesVersionKey = 'prefs_version';
  static const String _batchKey = 'inflight_batch';
  static const String _oneAtATimeKey = 'push_one_at_a_time';
  static const int _normalBatchRows = 50;
  static const int _normalBatchBytes = 1 << 20;
  static const int _serverBatchBytes = 4 << 20;

  final AppDatabase _db;
  final SyncProjection _projection;

  /// Capture edits only after this connection has been assigned to an account.
  Future<void> initializeAccount(String userId) => _db.transaction(() async {
    if (userId.isEmpty) {
      throw ArgumentError.value(userId, 'userId', 'Account ID is required.');
    }
    if (await hasPlanningData(_db)) {
      throw StateError('此本地规划库不能绑定旧版同步账号。');
    }
    final String? previous = await _readMeta(_accountKey);
    if (previous != null && previous != userId) {
      throw StateError('This database belongs to another account.');
    }
    await _writeMeta(_accountKey, userId);
  });

  @override
  Future<SyncPosition> position() => _db.transaction(() async {
    final String? epoch = await _readMeta(_epochKey);
    final String? seq = await _readMeta(_sequenceKey);
    return SyncPosition(epoch, seq == null ? 0 : int.parse(seq));
  });

  @override
  Stream<void> watchChanges() {
    return _db
        .customSelect(
          'SELECT COUNT(*) AS amount FROM sync_outbox',
          readsFrom: <ResultSetImplementation<Table, Object?>>{
            _db.syncOutbox,
            _db.tasks,
            _db.longTermGoals,
            _db.appSettingsEntries,
          },
        )
        .watch()
        .map<void>((_) {});
  }

  @override
  Future<int> pendingCount() async {
    final QueryRow row = await _db
        .customSelect('SELECT COUNT(*) AS amount FROM sync_outbox')
        .getSingle();
    return row.read<int>('amount');
  }

  @override
  Future<SyncJson?> preparePush(
    String epoch,
    String deviceId, {
    bool taskColorsSupported = true,
  }) => _remoteTransaction(() async {
    if (epoch != await _readMeta(_epochKey)) {
      throw StateError('A pull must establish the current sync epoch.');
    }
    final _PushBatch? current = await _inFlight();
    await _requireCompatibleTaskColors(taskColorsSupported);
    if (current != null) {
      if (current.request['epoch'] != epoch ||
          current.request['device_id'] != deviceId) {
        throw StateError('The stored batch belongs to another session.');
      }
      if (!taskColorsSupported && pushRequiresTaskColors(current.request)) {
        throw const SyncRemoteException(taskColorsUpgradeRequiredCode);
      }
      return current.request;
    }
    final int limit = await _readMeta(_oneAtATimeKey) == null
        ? _normalBatchRows
        : 1;
    final _PushBatch? batch = await _createBatch(epoch, deviceId, limit);
    if (batch == null) {
      return null;
    }
    await _writeMeta(_batchKey, batch.encode());
    return batch.request;
  });

  @override
  Future<void> acknowledge(SyncJson request, SyncJson response) =>
      _remoteTransaction(() async {
        final _PushBatch? batch = await _matchingBatch(request);
        if (batch == null) {
          return;
        }
        if (response['epoch'] != batch.request['epoch']) {
          throw const FormatException('Push receipt has a different epoch.');
        }
        final List<SyncJson> results = readObjects(response['tasks']);
        final Map<String, SyncJson> returned = <String, SyncJson>{
          for (final SyncJson item in results) item['id']! as String: item,
        };
        final SyncJson? prefs = response['preferences'] == null
            ? null
            : asObject(response['preferences']);
        final Set<String> affected = <String>{};
        final List<SyncOutboxRow> acknowledged = await _batchRows(batch);
        final int tasks = acknowledged
            .where((SyncOutboxRow row) => row.entityType == taskEntity)
            .length;
        if (acknowledged.length != batch.revisions.length ||
            returned.length != tasks ||
            results.length != tasks ||
            (prefs != null) != (acknowledged.length > tasks)) {
          throw const FormatException('Push receipt does not match the batch.');
        }
        bool changedPrefs = false;
        for (final SyncOutboxRow row in acknowledged) {
          if (row.entityType == preferencesEntity) {
            if (prefs == null) {
              throw const FormatException('Push receipt omitted preferences.');
            }
            await _rememberPreferences(prefs);
            changedPrefs = true;
            await advanceDependentEdits(row, prefs);
          } else {
            final SyncJson? result = returned[row.entityId];
            if (result == null) {
              throw const FormatException('Push receipt omitted a task.');
            }
            await _projection.remember(taskEntity, row.entityId, result);
            for (final SyncJson conflict in readObjects(result['conflicts'])) {
              await _projection.rememberConflict(conflict);
            }
            affected.add(row.entityId);
            await advanceDependentEdits(row, result);
          }
        }
        await _deleteRevisions(batch.revisions);
        await _deleteMeta(_batchKey);
        await _deleteMeta(_oneAtATimeKey);
        await _projection.rebuildTasks(affected);
        if (changedPrefs) {
          await _projection.rebuildPreferences();
        }
      });

  @override
  Future<void> rejectPush(SyncJson request, String reason) =>
      _remoteTransaction(() async {
        final _PushBatch? batch = await _matchingBatch(request);
        if (batch == null) {
          return;
        }
        await _deleteMeta(_batchKey);
        if (batch.revisions.length > 1) {
          await _writeMeta(_oneAtATimeKey, '1');
          return;
        }
        for (final SyncOutboxRow row in await _batchRows(batch)) {
          await _recordRejected(row, reason);
        }
      });

  @override
  Future<void> applyPull(SyncJson page) => _remoteTransaction(() async {
    final SyncPosition initial = await position();
    final String epoch = page['epoch']! as String;
    if (initial.epoch != null && epoch != initial.epoch) {
      throw const FormatException('Pull page has a different epoch.');
    }
    await _requireCompatibleTaskColors(page['task_colors'] == true);
    final int next = page['next_seq']! as int;
    await _applyCommits(readObjects(page['commits']), initial.sequence, next);
    await _writeMeta(_epochKey, epoch);
    await _writeMeta(_sequenceKey, next.toString());
  });

  @override
  Future<void> replaceBaseline(
    String epoch,
    List<SyncJson> commits,
    int nextSeq, {
    bool taskColorsSupported = true,
  }) => _remoteTransaction(() async {
    await _requireCompatibleTaskColors(taskColorsSupported);
    final List<TaskRow> existing = await _db.select(_db.tasks).get();
    // A parent may have historical children. Remove those references before
    // clearing authoritative rows, with change capture suppressed.
    await _db
        .update(_db.tasks)
        .write(const TasksCompanion(parentId: Value<String?>(null)));
    await _db.delete(_db.tasks).go();
    await _db.delete(_db.syncShadows).go();
    await _deleteMeta(_batchKey);
    await _deleteMeta(_oneAtATimeKey);
    await _deleteMeta(_preferencesVersionKey);

    // Versions can be reused after a restore. Base zero marks these edits
    // concurrent with any restored state without losing the actual edit.
    await _db
        .update(_db.syncOutbox)
        .write(const SyncOutboxCompanion(baseVersion: Value<int>(0)));
    final List<SyncOutboxRow> pending = await _db.select(_db.syncOutbox).get();
    await _applyCommits(
      commits,
      0,
      nextSeq,
      additionallyAffected: <String>{
        for (final SyncOutboxRow row in pending)
          if (row.entityType == taskEntity) row.entityId,
      },
      previous: <String, TaskRow>{
        for (final TaskRow row in existing) row.id: row,
      },
      resetPreferences: true,
    );
    await _writeMeta(_epochKey, epoch);
    await _writeMeta(_sequenceKey, nextSeq.toString());
  });

  Future<void> _applyCommits(
    List<SyncJson> commits,
    int start,
    int next, {
    Set<String> additionallyAffected = const <String>{},
    Map<String, TaskRow> previous = const <String, TaskRow>{},
    bool resetPreferences = false,
  }) async {
    final Set<String> affected = <String>{...additionallyAffected};
    int sequence = start;
    bool changedPrefs = resetPreferences;
    for (final SyncJson commit in commits) {
      sequence++;
      if (commit['seq'] != sequence) {
        throw const FormatException('Non-consecutive synchronization commit.');
      }
      for (final SyncJson task in readObjects(commit['tasks'])) {
        final String id = task['id']! as String;
        await _projection.remember(taskEntity, id, task);
        affected.add(id);
      }
      for (final SyncJson conflict in readObjects(commit['conflicts'])) {
        await _projection.rememberConflict(conflict);
      }
      if (commit['preferences'] != null) {
        await _rememberPreferences(asObject(commit['preferences']));
        changedPrefs = true;
      }
    }
    if (sequence != next) {
      throw const FormatException(
        'Synchronization cursor does not match page.',
      );
    }
    await _projection.rebuildTasks(affected, previous: previous);
    if (changedPrefs) {
      await _projection.rebuildPreferences();
    }
  }

  Future<void> _rememberPreferences(SyncJson record) async {
    await _projection.remember(preferencesEntity, preferencesEntity, record);
    final SyncJson? effective = await _projection.shadow(
      preferencesEntity,
      preferencesEntity,
    );
    await _writeMeta(
      _preferencesVersionKey,
      effective!['server_version'].toString(),
    );
  }

  Future<_PushBatch?> _createBatch(
    String epoch,
    String deviceId,
    int limit,
  ) async {
    while (true) {
      final List<SyncOutboxRow> rows =
          await (_db.select(_db.syncOutbox)
                ..orderBy(<OrderingTerm Function($SyncOutboxTable)>[
                  ($SyncOutboxTable table) => OrderingTerm.asc(table.revision),
                ])
                ..limit(limit))
              .get();
      if (rows.isEmpty) return null;

      final String batchId = const Uuid().v7();
      final List<SyncJson> tasks = <SyncJson>[];
      final List<int> revisions = <int>[];
      SyncJson? preferences;
      final Set<String> taskIds = <String>{};
      _PushBatch? batch;
      for (final SyncOutboxRow row in rows) {
        if (row.entityType == taskEntity) {
          if (!taskIds.add(row.entityId)) break;
        } else if (preferences != null) {
          break;
        }

        final SyncJson mutation = await _mutation(row);
        if (row.entityType == taskEntity) {
          tasks.add(mutation);
        } else {
          preferences = mutation;
        }
        final SyncJson request = <String, Object?>{
          'batch_id': batchId,
          'epoch': epoch,
          'device_id': deviceId,
          'tasks': List<SyncJson>.of(tasks),
          'preferences': ?preferences,
        };
        final int bytes = utf8.encode(jsonEncode(request)).length;
        if (batch != null && bytes > _normalBatchBytes) break;
        if (bytes > _serverBatchBytes) {
          await _recordRejected(row, '单条修改超过服务器 4 MiB 请求限制');
          break;
        }
        revisions.add(row.revision);
        batch = _PushBatch(request, List<int>.of(revisions));
      }
      if (batch != null) return batch;
    }
  }

  Future<SyncJson> _mutation(SyncOutboxRow row) async {
    final SyncJson payload = decodeObject(row.payload);
    final SyncJson? authoritative = await _projection.shadow(
      row.entityType,
      row.entityId,
    );
    final int baseVersion = authoritative == null ? 0 : row.baseVersion;
    final List<String> fields = authoritative == null
        ? const <String>[]
        : decodeFields(row.fields);
    if (row.entityType == preferencesEntity) {
      return <String, Object?>{
        'base_version': baseVersion,
        'prefs': payload,
        'updated_at': row.updatedAt,
        if (fields.isNotEmpty) 'fields': fields,
      };
    }
    if (payload['color_key'] == null ||
        (fields.isNotEmpty && !fields.contains('color_key'))) {
      // Null is implicit on creation and on an explicit color group clear.
      payload.remove('color_key');
    }
    return <String, Object?>{
      ...payload,
      'base_version': baseVersion,
      if (fields.isNotEmpty) 'fields': fields,
    };
  }

  Future<void> _requireCompatibleTaskColors(bool supported) async {
    if (supported) return;
    final QueryRow? protected = await _db.customSelect('''
      SELECT 1 FROM tasks WHERE color_key IS NOT NULL
      UNION ALL
      SELECT 1 FROM sync_outbox WHERE entity_type = 'task' AND (
        json_extract(payload, '\$.color_key') IS NOT NULL OR
        EXISTS (SELECT 1 FROM json_each(fields) WHERE value = 'color_key')
      )
      LIMIT 1
    ''').getSingleOrNull();
    if (protected != null) {
      throw const SyncRemoteException(taskColorsUpgradeRequiredCode);
    }
  }

  Future<void> _recordRejected(SyncOutboxRow row, String reason) async {
    final bool isTask = row.entityType == taskEntity;
    await _db
        .into(_db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            id: 'rejected-${row.revision}',
            taskId: Value<String?>(isTask ? row.entityId : null),
            fieldName: isTask ? 'rejected_task' : 'rejected_preferences',
            localValue: Value<String?>(row.payload),
            remoteValue: Value<String?>(reason),
            createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    await _deleteRevisions(<int>[row.revision]);
    await _deleteMeta(_oneAtATimeKey);
    if (isTask) {
      await _projection.rebuildTasks(<String>{row.entityId});
    } else {
      await _projection.rebuildPreferences();
    }
  }

  /// Called in the same transaction that consumes an acknowledged revision.
  Future<void> advanceDependentEdits(
    SyncOutboxRow sent,
    SyncJson outcome,
  ) async {
    final int version = outcome['server_version']! as int;
    // A local successor may depend on its earlier edit. Advance the base
    // only if no intervening revision from another device was merged.
    if (version != sent.baseVersion + 1 ||
        outcome['resolution'] == 'conflict_lww') {
      return;
    }
    await (_db.update(_db.syncOutbox)..where(
          ($SyncOutboxTable t) =>
              t.entityType.equals(sent.entityType) &
              t.entityId.equals(sent.entityId) &
              t.revision.isBiggerThanValue(sent.revision) &
              t.baseVersion.equals(sent.baseVersion),
        ))
        .write(SyncOutboxCompanion(baseVersion: Value<int>(version)));
  }

  Future<T> _remoteTransaction<T>(Future<T> Function() action) =>
      _db.transaction(() async {
        if (await isPlanningAccount(_db)) throw StateError('此账号已启用新版同步。');
        if (await _readMeta(_accountKey) == null) {
          throw StateError('Initialize an account database before syncing.');
        }
        await _writeMeta(_remoteKey, '1');
        try {
          return await action();
        } finally {
          await _deleteMeta(_remoteKey);
        }
      });

  Future<_PushBatch?> _matchingBatch(SyncJson request) async {
    final _PushBatch? batch = await _inFlight();
    if (batch?.request['batch_id'] != request['batch_id']) return null;
    if (batch != null && jsonEncode(batch.request) != jsonEncode(request)) {
      throw const FormatException(
        'Push request does not match the stored batch.',
      );
    }
    return batch;
  }

  Future<_PushBatch?> _inFlight() async {
    final String? saved = await _readMeta(_batchKey);
    return saved == null ? null : _PushBatch.decode(saved);
  }

  Future<List<SyncOutboxRow>> _batchRows(_PushBatch batch) => (_db.select(
    _db.syncOutbox,
  )..where(($SyncOutboxTable t) => t.revision.isIn(batch.revisions))).get();

  Future<void> _deleteRevisions(List<int> revisions) => (_db.delete(
    _db.syncOutbox,
  )..where(($SyncOutboxTable t) => t.revision.isIn(revisions))).go();

  Future<String?> _readMeta(String key) async {
    final SyncMetaRow? row = await (_db.select(
      _db.syncMeta,
    )..where(($SyncMetaTable t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _writeMeta(String key, String value) => _db
      .into(_db.syncMeta)
      .insertOnConflictUpdate(SyncMetaCompanion.insert(key: key, value: value));

  Future<void> _deleteMeta(String key) => (_db.delete(
    _db.syncMeta,
  )..where(($SyncMetaTable t) => t.key.equals(key))).go();
}

class _PushBatch {
  const _PushBatch(this.request, this.revisions);

  factory _PushBatch.decode(String json) {
    final SyncJson state = decodeObject(json);
    return _PushBatch(
      asObject(state['request']),
      (state['revisions']! as List<Object?>).cast<int>(),
    );
  }

  final SyncJson request;
  final List<int> revisions;

  String encode() =>
      jsonEncode(<String, Object?>{'request': request, 'revisions': revisions});
}
