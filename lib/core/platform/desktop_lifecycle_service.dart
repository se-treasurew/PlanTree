import 'package:flutter/foundation.dart';

/// Startup visibility policy decisions.
///
/// Guarantees a safe user-reachable window whenever tray initialization fails,
/// even if the app was launched with `--minimized`.
@immutable
class DesktopStartupPolicy {
  const DesktopStartupPolicy({
    required this.startMinimized,
    required this.trayInitialized,
  });

  static const String minimizedFlag = '--minimized';

  static bool hasMinimizedArg(List<String> args) {
    return args.any((String arg) => arg.trim().toLowerCase() == minimizedFlag);
  }

  final bool startMinimized;
  final bool trayInitialized;

  /// Only keep the main window hidden on startup if `--minimized` was passed
  /// AND the system tray is active so the user can still restore or quit.
  bool get shouldShowWindowOnStart => !startMinimized || !trayInitialized;
}

/// Platform-agnostic desktop window and tray lifecycle boundary.
///
/// Windows uses `WindowsDesktopLifecycleService`; unit tests and future
/// non-desktop targets (Android V2.0) inject `NoopDesktopLifecycleService`.
abstract class DesktopLifecycleService {
  bool get isDesktopSupported;
  bool get isTrayActive;
  bool get launchedMinimized;

  Future<void> initialize({
    required bool startMinimized,
    Future<void> Function()? onBeforeExit,
    VoidCallback? onSystemResume,
    VoidCallback? onToggleDesktopNote,
  });

  /// Registers the UI's close-request policy after its dialog host is ready.
  ///
  /// Passing `null` restores normal native closing. Explicit [exitApplication]
  /// calls bypass this handler, and repeated close requests are serialized.
  Future<void> setCloseRequestHandler(Future<void> Function()? handler);

  /// Ensures system tray initialization has completed before code inspects
  /// [isTrayActive] (no-op if already initialized or unsupported).
  Future<void> ensureTrayReady();

  Future<void> showAndFocusWindow();

  Future<void> hideToTray();

  Future<void> exitApplication();

  Future<void> dispose();
}
