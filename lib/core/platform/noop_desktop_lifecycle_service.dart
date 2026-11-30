import 'package:flutter/foundation.dart';

import 'desktop_lifecycle_service.dart';

/// Safe fallback implementation for non-desktop platforms (Android V2.0)
/// and widget/unit tests.
class NoopDesktopLifecycleService implements DesktopLifecycleService {
  NoopDesktopLifecycleService({
    this.isDesktopSupported = false,
    this.isTrayActive = false,
  });

  @override
  final bool isDesktopSupported;

  @override
  final bool isTrayActive;

  bool _launchedMinimized = false;

  @override
  bool get launchedMinimized => _launchedMinimized;

  @override
  Future<void> initialize({
    required bool startMinimized,
    Future<void> Function()? onBeforeExit,
    VoidCallback? onSystemResume,
    VoidCallback? onToggleDesktopNote,
  }) async {
    _launchedMinimized = startMinimized;
  }

  @override
  Future<void> setCloseRequestHandler(Future<void> Function()? handler) async {}

  @override
  Future<void> ensureTrayReady() async {}

  @override
  Future<void> showAndFocusWindow() async {}

  @override
  Future<void> hideToTray() async {}

  @override
  Future<void> exitApplication() async {}

  @override
  Future<void> dispose() async {}
}
