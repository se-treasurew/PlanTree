class SyncAccount {
  const SyncAccount({
    required this.server,
    required this.userId,
    required this.username,
    this.email,
    this.allowInsecureHttp = false,
  });

  final Uri server;
  final String userId;
  final String username;
  final String? email;
  final bool allowInsecureHttp;
}

class SyncProfile {
  const SyncProfile({
    required this.deviceId,
    this.activeAccount,
    this.lastServer,
    this.lastUsername,
    this.lastAllowInsecureHttp = false,
    this.rememberPassword = false,
  });

  final String deviceId;
  final SyncAccount? activeAccount;
  final Uri? lastServer;
  final String? lastUsername;
  final bool lastAllowInsecureHttp;
  final bool rememberPassword;
}
