/// JSON objects exchanged by the versioned PlanTree sync protocol.
typedef SyncJson = Map<String, Object?>;

class SyncPosition {
  const SyncPosition(this.epoch, this.sequence);

  final String? epoch;
  final int sequence;
}

/// Account database boundary. Batch bodies and cursor changes are durable.
abstract interface class LocalSyncBackend {
  Future<SyncPosition> position();

  Future<SyncJson?> preparePush(
    String epoch,
    String deviceId, {
    bool taskColorsSupported = true,
  });

  Future<void> acknowledge(SyncJson request, SyncJson response);

  Future<void> applyPull(SyncJson page);

  Future<void> replaceBaseline(
    String epoch,
    List<SyncJson> commits,
    int nextSeq, {
    bool taskColorsSupported = true,
  });

  Future<void> rejectPush(SyncJson request, String reason);

  Future<int> pendingCount();

  Stream<void> watchChanges();
}

abstract interface class SyncRemote {
  Future<SyncJson> push(SyncJson request);

  Future<SyncJson> pull(String? epoch, int since, {int limit = 100});

  Stream<int> subscribe();

  void dispose();
}

/// Only authenticated planning endpoints implement this additional handshake.
abstract interface class PlanningRemote implements SyncRemote {
  Future<SyncJson> status();
  Future<SyncJson> upgrade(SyncJson confirmation);
}

class SyncRemoteException implements Exception {
  const SyncRemoteException(this.code, [this.message, this.status]);

  final String code;
  final String? message;
  final int? status;

  @override
  String toString() => message ?? code;
}

/// An older server cannot safely accept or overwrite the local task colors.
const String taskColorsUpgradeRequiredCode = 'task_colors_upgrade_required';
