class SyncAccount {
  const SyncAccount({
    required this.server,
    required this.userId,
    required this.username,
  });

  final Uri server;
  final String userId;
  final String username;
}

class SyncProfile {
  const SyncProfile({
    required this.deviceId,
    this.activeAccount,
    this.lastServer,
  });

  final String deviceId;
  final SyncAccount? activeAccount;
  final Uri? lastServer;
}
