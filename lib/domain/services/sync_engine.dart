enum SyncPhase { offline, pending, syncing, synced, needsAttention }

class SyncStatus {
  const SyncStatus({
    required this.phase,
    this.pending = 0,
    this.error,
    this.lastSyncedAt,
    this.taskColorsUpgradeRequired = false,
  });

  final SyncPhase phase;
  final int pending;
  final String? error;
  final DateTime? lastSyncedAt;
  final bool taskColorsUpgradeRequired;
}

abstract interface class SyncEngine {
  SyncStatus get currentStatus;

  Stream<SyncStatus> get status;

  void start();

  Future<void> synchronize();

  Future<void> close();
}
