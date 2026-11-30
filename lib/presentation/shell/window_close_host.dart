import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_lifecycle_service.dart';
import '../../domain/models/app_settings.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import 'window_close_dialog.dart';

/// Handles close requests from Windows once the app has a Navigator.
class WindowCloseHost extends ConsumerStatefulWidget {
  const WindowCloseHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WindowCloseHost> createState() => _WindowCloseHostState();
}

class _WindowCloseHostState extends ConsumerState<WindowCloseHost> {
  late final DesktopLifecycleService _lifecycle;
  bool _handlingClose = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = ref.read(desktopLifecycleServiceProvider);
    if (_lifecycle.isDesktopSupported) {
      unawaited(_setCloseHandler(_handleClose));
    }
  }

  @override
  void dispose() {
    if (_lifecycle.isDesktopSupported) {
      unawaited(_setCloseHandler(null));
    }
    super.dispose();
  }

  Future<void> _setCloseHandler(Future<void> Function()? handler) async {
    try {
      await _lifecycle.setCloseRequestHandler(handler);
    } catch (error) {
      debugPrint('Could not configure the window close handler: $error');
    }
  }

  Future<void> _handleClose() async {
    if (!mounted || _handlingClose) {
      return;
    }
    _handlingClose = true;
    try {
      await _lifecycle.ensureTrayReady();
      if (!mounted) {
        return;
      }
      final WindowCloseBehavior behavior = await _readCloseBehavior();
      if (!mounted) {
        return;
      }
      if (behavior == WindowCloseBehavior.exit) {
        await _lifecycle.exitApplication();
        return;
      }
      if (behavior == WindowCloseBehavior.hideToTray &&
          _lifecycle.isTrayActive) {
        await _lifecycle.hideToTray();
        return;
      }

      // Ensure the window is visible/focused before prompting (e.g., if closed
      // from a minimized Windows taskbar preview).
      await _lifecycle.showAndFocusWindow();
      if (!mounted) {
        return;
      }

      final settingsRepository = ref.read(settingsRepositoryProvider);
      final WindowCloseBehavior? choice = await showWindowCloseDialog(
        context,
        trayAvailable: _lifecycle.isTrayActive,
        onRemember: (WindowCloseBehavior choice) async {
          await settingsRepository.setWindowCloseBehavior(choice);
        },
      );
      if (!mounted) {
        return;
      }
      switch (choice) {
        case WindowCloseBehavior.hideToTray:
          await _lifecycle.hideToTray();
        case WindowCloseBehavior.exit:
          await _lifecycle.exitApplication();
        case WindowCloseBehavior.ask || null:
          break;
      }
    } finally {
      _handlingClose = false;
    }
  }

  Future<WindowCloseBehavior> _readCloseBehavior() async {
    final AppSettings cached =
        ref.read(appSettingsStreamProvider).value ?? AppSettings.defaults;
    try {
      final AppSettings latest = await ref
          .read(settingsRepositoryProvider)
          .getSettings();
      return latest.windowCloseBehavior;
    } catch (error) {
      debugPrint('Could not read the window close setting: $error');
      return cached.windowCloseBehavior;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
