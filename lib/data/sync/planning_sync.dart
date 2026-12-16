import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/domain_exception.dart';
import '../../domain/models/plan_event.dart';
import '../../domain/repositories/sync_backend.dart';
import '../../domain/services/plan_history_service.dart';
import '../../domain/services/planning_backup_service.dart';
import '../../domain/services/planning_sync_rules.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import '../local/tables/planning_capture.dart';
import '../repositories/local_task_repository.dart';
import '../repositories/planning_journal.dart';
import 'local_sync_backend.dart';
import 'sync_projection.dart';
import 'sync_pull_runner.dart';
import 'sync_record.dart';

part 'planning_negotiation.dart';
part 'planning_outbox.dart';
part 'planning_pull.dart';
part 'planning_rebase.dart';
part 'planning_materialize.dart';

/// Per-account coordinator. Network work never holds a SQLite transaction.
/// No cursor or receipt is consumed before the corresponding commit is saved.
final class PlanningSync {
  PlanningSync(
    this._db,
    this.remote, {
    required this.userId,
    required this.deviceId,
  }) : _projection = SyncProjection(_db),
       _legacy = DriftSyncBackend(_db);

  final AppDatabase _db;
  final PlanningRemote remote;
  final String userId;
  final String deviceId;
  final SyncProjection _projection;
  final DriftSyncBackend _legacy;
  Future<void>? _running;
  static const _flight = 'planning_inflight';
  static const _rules = PlanningSyncRules();

  Future<String?> _meta(String key) async => (await (_db.select(
    _db.syncMeta,
  )..where((m) => m.key.equals(key))).getSingleOrNull())?.value;

  Future<void> _set(String key, String value) => _db
      .into(_db.syncMeta)
      .insertOnConflictUpdate(SyncMetaCompanion.insert(key: key, value: value));

  Future<void> _remove(String key) =>
      (_db.delete(_db.syncMeta)..where((m) => m.key.equals(key))).go();

  Future<T> _apply<T>(Future<T> Function() action) => _db.transaction(() async {
    if (await _meta('account_id') != userId || !await isPlanningAccount(_db)) {
      throw const DomainValidationException('请先核对当前账号的同步版本。');
    }
    await _set('applying_remote', '1');
    try {
      return await action();
    } finally {
      await _remove('applying_remote');
    }
  });

  Future<int> pendingCount() => _legacy.pendingCount();
  Future<bool> get active => isPlanningAccount(_db);
  Future<SyncPosition> position() => _legacy.position();

  Future<void> synchronize({
    bool confirmRestore = false,
    String? confirmedEpoch,
  }) => _running ??= _run(confirmRestore, confirmedEpoch).whenComplete(() {
    _running = null;
  });

  Future<void> _run(bool confirmRestore, String? confirmedEpoch) async {
    final s = await inspect();
    if (confirmedEpoch != null && s.epoch != confirmedEpoch) {
      throw const SyncRemoteException('sync_reset_required');
    }
    if (!s.enabled || !await active) {
      throw const SyncRemoteException('sync_protocol_mismatch');
    }
    final local = await position();
    final restored =
        local.epoch != null &&
        (s.epoch != local.epoch || s.latest < local.sequence);
    if (restored && !confirmRestore) {
      throw const SyncRemoteException('sync_reset_required');
    }
    if (restored || await _meta('planning_rebuild') != null) {
      await _pull(reset: true, minSequence: s.latest, expectedEpoch: s.epoch);
    } else if ((local.epoch == null || s.latest != local.sequence) &&
        await _meta(_flight) == null) {
      await _pull(minSequence: s.latest, expectedEpoch: s.epoch);
    }
    // Yield to callers on a long backlog. Every completed operation is
    // durable and the next call resumes at the exact same boundary.
    for (var i = 0; i < 32; i++) {
      final batch = await _prepare();
      if (batch == null) return;
      final request = asObject(batch['request']);
      if (request['device_id'] != deviceId) {
        throw const SyncRemoteException('device_mismatch');
      }
      final SyncJson response;
      try {
        response = await remote.push(request);
      } on SyncRemoteException catch (e) {
        if (e.code == 'sync_cursor_changed') {
          await _pull(retry: batch);
          continue;
        }
        if (e.code == 'plan_revision_conflict' ||
            e.code == 'invalid_sync' ||
            e.code == 'payload_too_large') {
          await _pull(rejected: batch);
          continue;
        }
        rethrow;
      }
      _verifyReceipt(request, response);
      await _pull(
        confirmed: batch,
        confirmedPreferences: response['preferences'] as SyncJson?,
        minSequence: response['latest_seq']! as int,
      );
    }
  }
}

final class PlanningStatus {
  const PlanningStatus(
    this.enabled,
    this.epoch,
    this.latest,
    this.pending,
    this.inFlight,
  );
  final bool enabled;
  final String epoch;
  final int latest;
  final int pending;
  final bool inFlight;
  bool get hasLegacyChanges => pending > 0 || inFlight;
}
