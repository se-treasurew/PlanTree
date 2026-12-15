part of 'planning_sync.dart';

extension PlanningNegotiation on PlanningSync {
  Future<PlanningStatus> inspect() async {
    final SyncJson s;
    try {
      s = await remote.status();
    } on SyncRemoteException catch (e) {
      if (e.status == 404 || e.status == 405) {
        throw const SyncRemoteException('planning_unavailable');
      }
      rethrow;
    }
    _checkIdentity(s);
    final owner = await _meta('account_id');
    if (owner != null && owner != userId) {
      throw const SyncRemoteException('account_mismatch');
    }
    if (!await active && await hasPlanningData(_db)) {
      throw const DomainValidationException('请使用账号专用库，不能直接上传本机演练数据。');
    }
    return PlanningStatus(
      s['protocol_version'] == 2,
      s['epoch']! as String,
      s['latest_seq']! as int,
      await pendingCount(),
      await _meta('inflight_batch') != null,
    );
  }

  void _checkIdentity(SyncJson s) {
    if (s['user_id'] != userId || userId.isEmpty || deviceId.isEmpty) {
      throw const SyncRemoteException('account_mismatch');
    }
    if (!const {1, 2}.contains(s['protocol_version']) ||
        s['long_term_goals'] != true ||
        s['plan_history'] != true ||
        s['epoch'] is! String ||
        s['epoch'] == '' ||
        s['latest_seq'] is! int ||
        (s['latest_seq']! as int) < 0) {
      throw const SyncRemoteException('planning_unavailable');
    }
  }

  /// Caller has synced the legacy workspace and exported the backup for
  /// this exact cursor. Concurrent legacy uploads invalidate the request.
  Future<void> upgrade({
    required bool backupConfirmed,
    required bool devicesSynced,
    required SyncPosition backedUpPosition,
  }) async {
    if (!backupConfirmed || !devicesSynced) {
      throw const SyncRemoteException('confirmation_required');
    }
    final s = await inspect();
    if (s.enabled) throw const SyncRemoteException('sync_protocol_mismatch');
    if (s.hasLegacyChanges) throw const SyncRemoteException('legacy_pending');
    final p = await position();
    if (p.epoch != s.epoch ||
        p.sequence != s.latest ||
        p.sequence != backedUpPosition.sequence ||
        p.epoch != backedUpPosition.epoch ||
        await _meta('account_id') != userId) {
      throw const SyncRemoteException('sync_cursor_changed');
    }
    final result = await remote.upgrade({
      'backup_confirmed': backupConfirmed,
      'devices_synced': devicesSynced,
      'expected_seq': p.sequence,
      'epoch': p.epoch,
    });
    _checkIdentity(result);
    if (result['protocol_version'] != 2 || result['epoch'] != p.epoch) {
      throw const SyncRemoteException('sync_protocol_mismatch');
    }
    await _activate(reviewLegacy: false);
    await synchronize();
  }

  /// Joining a previously upgraded account is separate from upgrading it.
  /// An old offline device must explicitly preserve and review its backlog.
  Future<void> join({bool reviewLegacy = false}) async {
    final status = await inspect();
    if (!status.enabled) {
      throw const SyncRemoteException('sync_protocol_mismatch');
    }
    if (!await active) await _activate(reviewLegacy: reviewLegacy);
    await synchronize();
  }

  Future<void> _activate({
    required bool reviewLegacy,
  }) => _db.transaction(() async {
    final owner = await _meta('account_id');
    if (owner == null) {
      final occupied = await _db
          .customSelect(
            'SELECT 1 FROM tasks UNION ALL SELECT 1 FROM sync_outbox LIMIT 1',
          )
          .getSingleOrNull();
      if (occupied != null) throw const DomainValidationException('请先使用空白账号库。');
    }
    await _legacy.initializeAccount(userId);
    final rows = await (_db.select(
      _db.syncOutbox,
    )..orderBy([(t) => OrderingTerm.asc(t.revision)])).get();
    final flight = await _meta('inflight_batch');
    if (rows.isNotEmpty || flight != null) {
      if (!reviewLegacy) throw const SyncRemoteException('legacy_pending');
      // Move to review and rebuild the authenticated baseline in one
      // transaction. Preserve a lost V2 response as well as each local edit.
      final queued = <_Key, SyncJson>{};
      for (final row in rows) {
        final key = (row.entityType, row.entityId);
        final original =
            queued[key] ?? await _projection.shadow(key.$1, key.$2);
        final after = decodeObject(row.payload);
        queued[key] = after;
        final fields = decodeFields(row.fields);
        final oldCount = original?['defer_count'];
        final explicitDefer =
            row.entityType == taskEntity &&
            fields.contains('period') &&
            oldCount is int &&
            after['defer_count'] == oldCount + 1;
        await _draft('legacy-${row.revision.toString().padLeft(20, '0')}', [
          {
            'type': row.entityType,
            'id': row.entityId,
            'before': original,
            'after': after,
            'fields': fields,
            'base_version': row.baseVersion,
            if (explicitDefer) 'legacy_defer': true,
          },
        ], 'legacy');
      }
      if (flight != null) await _set('legacy_review_receipt', flight);
      await _remove('inflight_batch');
      await _db.delete(_db.syncOutbox).go();
      await _set('planning_rebuild', '1');
    } else {
      // A legacy client can persist the push receipt before it pulls the
      // same commit. Its shadow is then ahead of its last complete cursor.
      final ahead = await _db
          .customSelect(
            "SELECT 1 FROM sync_shadows WHERE json_extract(payload,'\$.server_seq') > ? LIMIT 1",
            variables: [Variable.withInt((await position()).sequence)],
          )
          .getSingleOrNull();
      if (ahead != null) await _set('planning_rebuild', '1');
    }
    await _set('planning_protocol', '2');
    await installPlanningCapture(_db);
  });
}
