/// Helper ensuring executable paths registered in Windows `Run` keys are safely
/// quoted when passed alongside CLI arguments such as `--minimized`.
abstract final class StartupCommandFormatter {
  static String quoteExecutablePath(String rawPath) {
    final String trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      return trimmed;
    }
    if (trimmed.startsWith('"') && trimmed.endsWith('"') && trimmed.length >= 2) {
      return trimmed;
    }
    return '"$trimmed"';
  }
}

/// Platform-agnostic contract for registering/unregistering silent login
/// startup (`--minimized`).
abstract class StartupLaunchService {
  bool get isSupported;

  Future<void> initialize();

  Future<bool> isEnabled();

  Future<void> setEnabled(bool enabled);

  /// Best-effort startup reconciliation: if persisted settings say autostart is
  /// enabled, re-applies the registration so moved portable directories stay
  /// valid.
  Future<void> syncIfEnabled({required bool persistedEnabled});
}

/// Safe fallback for tests and non-desktop platforms (Android V2.0).
class NoopStartupLaunchService implements StartupLaunchService {
  NoopStartupLaunchService({this.isSupported = false});

  @override
  final bool isSupported;

  bool _enabled = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> isEnabled() async => _enabled;

  @override
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
  }

  @override
  Future<void> syncIfEnabled({required bool persistedEnabled}) async {
    if (persistedEnabled) {
      _enabled = true;
    }
  }
}
