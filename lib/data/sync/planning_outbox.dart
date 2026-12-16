part of 'planning_sync.dart';

typedef _Key = (String, String);

/// Payloads keep the original comparison point and the entire attempted
/// action. Only the desired snapshot and its single event go over the wire.
class _Intention {
  _Intention(this.row) : data = decodeObject(row.payload);
  final SyncOutboxRow row;
  final SyncJson data;
  _Key get key => (row.entityType, row.entityId);
  bool get goal => row.entityType == 'goal';
  String get operation => data['operation']! as String;
  List<String> get fields => decodeFields(row.fields);
  SyncJson? get before => data['before'] as SyncJson?;
  SyncJson get after => asObject(data['after']);
  SyncJson? get event => data['event'] as SyncJson?;
  SyncJson draft() => {
    ...data,
    'type': row.entityType,
    'id': row.entityId,
    'fields': fields,
  };
}

extension _PlanningOutbox on PlanningSync {
  Future<SyncJson?> _prepare() => _apply(() async {
    final flight = await _meta(PlanningSync._flight);
    if (flight != null) return decodeObject(flight);
    final p = await position();
    if (p.epoch == null) throw const SyncRemoteException('sync_reset_required');
    final first =
        await (_db.select(_db.syncOutbox)
              ..orderBy([(t) => OrderingTerm.asc(t.revision)])
              ..limit(1))
            .getSingleOrNull();
    if (first == null) return null;
    final tasks = <SyncJson>[];
    final goals = <SyncJson>[];
    final revisions = <int>[];
    final batchId = const Uuid().v7();
    final request = <String, Object?>{
      'batch_id': batchId,
      'base_seq': p.sequence,
      'epoch': p.epoch,
      'device_id': deviceId,
      'tasks': tasks,
    };
    if (first.entityType == preferencesEntity) {
      revisions.add(first.revision);
      request['preferences'] = {
        'base_version': first.baseVersion,
        'updated_at': first.updatedAt,
        // A first preference mutation must carry the complete snapshot.
        if (await _meta('prefs_version') != null)
          'fields': decodeFields(first.fields),
        'prefs': decodeObject(first.payload),
      };
    } else {
      final operation = _Intention(first).operation;
      final rows =
          await (_db.select(_db.syncOutbox)
                ..where((r) => r.revision.isBiggerOrEqualValue(first.revision))
                ..orderBy([(t) => OrderingTerm.asc(t.revision)])
                ..limit(PlanningSyncRules.maxEntities + 1))
              .get();
      for (final row in rows) {
        if (row.entityType == preferencesEntity) break;
        final item = _Intention(row);
        if (item.operation != operation) break;
        revisions.add(row.revision);
        final shadow = await _projection.shadow(row.entityType, row.entityId);
        final mutation =
            <String, Object?>{
                ...item.after,
                'base_version': shadow?['server_version'] ?? 0,
                'event': ?item.event,
              }
              ..remove('server_version')
              ..remove('server_seq')
              ..remove('last_modified_by');
        (item.goal ? goals : tasks).add(mutation);
      }
      if (goals.isNotEmpty) request['goals'] = goals;
    }
    if (revisions.length > PlanningSyncRules.maxEntities ||
        utf8.encode(jsonEncode(request)).length >
            PlanningSyncRules.maxRequestBytes) {
      throw const SyncRemoteException(
        'operation_too_large',
        '单次操作超过同步上限。修改已保留，请导出备份后处理。',
      );
    }
    final batch = <String, Object?>{'request': request, 'revisions': revisions};
    await _set(PlanningSync._flight, jsonEncode(batch));
    return batch;
  });

  void _verifyReceipt(SyncJson request, SyncJson response) {
    final base = request['base_seq']! as int;
    final latest = response['latest_seq'];
    if (response['protocol_version'] != 2 ||
        response['epoch'] != request['epoch'] ||
        latest is! int ||
        latest < base ||
        latest > base + 1 ||
        (response['preferences'] == null) != (request['preferences'] == null)) {
      throw const FormatException('同步回执与本次提交不一致。');
    }
    for (final key in ['goals', 'tasks']) {
      final sent = readObjects(request[key]);
      final received = readObjects(response[key]);
      final byId = {for (final r in received) r['id']: r};
      if (sent.length != received.length ||
          byId.length != sent.length ||
          (sent.isNotEmpty && latest != base + 1)) {
        throw const FormatException('同步回执数量不匹配。');
      }
      for (final m in sent) {
        final r = byId[m['id']];
        if (r == null ||
            r['server_version'] != (m['base_version']! as int) + 1 ||
            r['server_seq'] != latest ||
            r['plan_revision_id'] != m['plan_revision_id']) {
          throw const FormatException('服务器没有确认当前修订。');
        }
      }
    }
  }

  Future<void> _draft(String id, List<SyncJson> rows, String reason) async {
    final task = rows.where((r) => r['type'] == 'task').firstOrNull;
    await _db
        .into(_db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            id: 'plan-$id',
            taskId: Value(task?['id'] as String?),
            fieldName: 'plan_$reason',
            localValue: Value(jsonEncode({'changes': rows})),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> _consume(SyncJson batch, {required bool rejected}) async {
    final ids = (batch['revisions']! as List<Object?>).cast<int>();
    final entries = await (_db.select(
      _db.syncOutbox,
    )..where((t) => t.revision.isIn(ids))).get();
    if (entries.length != ids.length) {
      throw const FormatException('同步批次与待发记录不一致。');
    }
    if (rejected) {
      final key = asObject(batch['request'])['batch_id']! as String;
      await _draft(key, [
        for (final row in entries)
          if (row.entityType != preferencesEntity)
            _Intention(row).draft()
          else
            {
              'type': row.entityType,
              'after': decodeObject(row.payload),
              'fields': decodeFields(row.fields),
            },
      ], 'rejected');
    }
    await (_db.delete(_db.syncOutbox)..where((t) => t.revision.isIn(ids))).go();
  }
}
