part of 'account_session_manager.dart';

/// Only legacy, task-only offline data can be represented by the V2 importer.
/// Recheck inside the read transaction even if a login dialog is already open.
Future<Map<String, dynamic>> _legacyOfflineBackup(
  AccountWorkspace offline,
) async {
  if (offline.planning == null) return offline.tasks.exportBackupPayload();
  final db = offline.database;
  return db.transaction(() async {
    await requireOfflinePlanning(db);
    if (await hasPlanningContent(db)) {
      throw const SyncRemoteException('planning_import_unsupported');
    }
    final rows = await db.select(db.tasks).get();
    return const BackupValidatorService().serializeBackup(
      rows.map(LocalTaskRepository.taskFromRow).toList(),
    );
  });
}

final class _AccountPlanning implements PlanningAccountController {
  const _AccountPlanning(this.session);
  final AccountSessionManager session;

  @override
  Future<bool> hasOfflinePlanningContent() =>
      hasPlanningContent(session.offline.database);

  /// Refresh token rotation and handshake use the same single-writer boundary
  /// as login, sign-out and password changes. Never hold it while the user
  /// chooses a file or decides whether to upgrade.
  Future<T> _withSync<T>(
    Future<T> Function(PlanningSync, SyncAccount) action,
  ) async {
    late T result;
    await session._serialize(() async {
      final workspace = session._online;
      final account = session._profile.activeAccount;
      if (workspace == null || account == null || session._syncRequiresSignIn) {
        throw const SyncRemoteException('sign_in_required');
      }
      await session._stopSync();
      final client = await session._resumeClient(account);
      final sync = session._planningSync(workspace, client, account);
      try {
        result = await action(sync, account);
      } finally {
        // Activation is durable even if the first pull loses its response.
        // Never send this connection back through the legacy baseline code.
        try {
          if (await sync.active) {
            workspace._planning ??= LocalPlanningRepository(workspace.database);
          }
          if (!session._closed && identical(workspace, session._online)) {
            session._attach(workspace, client);
          } else {
            client.dispose();
          }
        } catch (_) {
          client.dispose();
          rethrow;
        }
      }
    });
    return result;
  }

  @override
  Future<PlanningReview> inspectPlanning() => _withSync(_review);

  Future<PlanningReview> _review(PlanningSync sync, SyncAccount account) async {
    final remote = await sync.inspect();
    final local = await sync.position();
    final active = await sync.active;
    final PlanningTransition transition;
    if (active) {
      if (!remote.enabled) {
        throw const SyncRemoteException('sync_protocol_mismatch');
      }
      transition =
          local.epoch != null &&
              (local.epoch != remote.epoch || local.sequence > remote.latest)
          ? PlanningTransition.restore
          : PlanningTransition.current;
    } else if (remote.enabled) {
      transition = remote.hasLegacyChanges
          ? PlanningTransition.review
          : PlanningTransition.join;
    } else {
      if (remote.hasLegacyChanges) {
        throw const SyncRemoteException('legacy_pending');
      }
      if (remote.epoch != local.epoch || remote.latest != local.sequence) {
        throw const SyncRemoteException('sync_cursor_changed');
      }
      transition = PlanningTransition.upgrade;
    }
    return (
      accountId: account.userId,
      server: account.server,
      transition: transition,
      epoch: remote.epoch,
      latest: remote.latest,
      localEpoch: local.epoch,
      sequence: local.sequence,
      pending: remote.pending,
      inFlight: remote.inFlight,
    );
  }

  @override
  Future<void> confirmPlanning(
    PlanningReview review, {
    required bool backupConfirmed,
    required bool devicesSynced,
  }) => _withSync((sync, account) async {
    if (review.accountId != account.userId || review.server != account.server) {
      throw const SyncRemoteException('account_mismatch');
    }
    if (!backupConfirmed &&
        review.transition != PlanningTransition.join &&
        review.transition != PlanningTransition.current) {
      throw const SyncRemoteException('confirmation_required');
    }
    if (review != await _review(sync, account)) {
      throw const SyncRemoteException('sync_cursor_changed');
    }
    switch (review.transition) {
      case PlanningTransition.upgrade:
        await sync.upgrade(
          backupConfirmed: backupConfirmed,
          devicesSynced: devicesSynced,
          backedUpPosition: SyncPosition(review.localEpoch, review.sequence),
        );
      case PlanningTransition.join:
      case PlanningTransition.review:
        await sync.join(
          reviewLegacy: review.transition == PlanningTransition.review,
        );
      case PlanningTransition.restore:
        await sync.synchronize(
          confirmRestore: true,
          confirmedEpoch: review.epoch,
        );
      case PlanningTransition.current:
        await sync.synchronize();
    }
  });

  @override
  Future<List<PlanningDraft>> planningDrafts() async {
    final workspace = session._online;
    if (workspace == null || workspace.planning == null) return const [];
    return PlanningDrafts(workspace.database).list();
  }

  @override
  Future<void> resolvePlanningDraft(
    PlanningDraft draft, {
    required bool apply,
    required List<ScheduleOverlapApproval> approvals,
  }) => session._serialize(() async {
    final workspace = session._online;
    if (workspace == null || workspace.planning == null) {
      throw const DomainValidationException('请在原账号中核对草稿。');
    }
    await PlanningDrafts(workspace.database)
        .resolve(draft, apply: apply, approvals: approvals);
  });
}
