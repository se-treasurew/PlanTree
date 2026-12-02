import '../../domain/services/sync_engine.dart';

/// Offline mode has no transport, subscriptions, or periodic timers.
class NoopSyncEngine implements SyncEngine {
  const NoopSyncEngine();

  @override
  SyncStatus get currentStatus => const SyncStatus(phase: SyncPhase.offline);

  @override
  Stream<SyncStatus> get status => const Stream<SyncStatus>.empty();

  @override
  void start() {}

  @override
  Future<void> synchronize() async {}

  @override
  Future<void> close() async {}
}
