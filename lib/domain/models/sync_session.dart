/// Identity returned by the selected PlanTree server.
class SyncUser {
  const SyncUser({required this.id, required this.username, this.email});

  final String id;
  final String username;
  final String? email;
}

/// The public part of a device session. The transport owns its credentials.
class SyncSession {
  const SyncSession({required this.user, required this.accessExpiresAt});

  final SyncUser user;
  final DateTime accessExpiresAt;
}

class SyncServerHealth {
  const SyncServerHealth({
    required this.serverVersion,
    required this.epoch,
    required this.allowRegistration,
    required this.requireEmailVerification,
    this.emailEnabled = false,
    this.taskColorsSupported = false,
  });

  final String serverVersion;
  final String epoch;
  final bool allowRegistration;
  final bool requireEmailVerification;
  final bool emailEnabled;
  final bool taskColorsSupported;
}
