import 'dart:io';

import 'package:launch_at_startup/launch_at_startup.dart';

import 'desktop_lifecycle_service.dart';
import 'startup_launch_service.dart';

/// Windows implementation of [StartupLaunchService] backed by locked
/// `launch_at_startup` (0.5.x), registering `"<exe>" --minimized` under the
/// current user's Windows `Run` registry key.
class WindowsStartupLaunchService implements StartupLaunchService {
  WindowsStartupLaunchService({
    this.appName = 'PlanTree',
    this.executablePathOverride,
  });

  final String appName;
  final String? executablePathOverride;
  bool _initialized = false;

  @override
  bool get isSupported => Platform.isWindows;

  @override
  Future<void> initialize() async {
    if (_initialized || !Platform.isWindows) {
      return;
    }
    final String rawExe = executablePathOverride ?? Platform.resolvedExecutable;
    launchAtStartup.setup(
      appName: appName,
      appPath: StartupCommandFormatter.quoteExecutablePath(rawExe),
      args: const <String>[DesktopStartupPolicy.minimizedFlag],
    );
    _initialized = true;
  }

  @override
  Future<bool> isEnabled() async {
    if (!Platform.isWindows) {
      return false;
    }
    await initialize();
    return launchAtStartup.isEnabled();
  }

  @override
  Future<void> setEnabled(bool enabled) async {
    if (!Platform.isWindows) {
      throw UnsupportedError('仅 Windows 桌面端支持开机静默自启。');
    }
    await initialize();
    final bool ok = enabled
        ? await launchAtStartup.enable()
        : await launchAtStartup.disable();
    if (!ok) {
      throw StateError(enabled ? '注册 Windows 开机自启项失败。' : '移除 Windows 开机自启项失败。');
    }
  }

  @override
  Future<void> syncIfEnabled({required bool persistedEnabled}) async {
    if (!Platform.isWindows || !persistedEnabled) {
      return;
    }
    try {
      await initialize();
      await launchAtStartup.enable();
    } catch (_) {
      // Non-fatal during cold start; user can re-toggle in Settings.
    }
  }
}
