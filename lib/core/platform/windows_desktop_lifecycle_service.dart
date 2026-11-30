import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart' as wm;

import '../theme/app_tokens.dart';
import 'desktop_lifecycle_service.dart';

/// Windows implementation of [DesktopLifecycleService].
///
/// Uses `window_manager` (`nativeapi`) only for initial sizing/centering/theme,
/// while delegating `WM_CLOSE` interception, reliable foreground activation,
/// hide-to-tray, and clean mutex-releasing shutdown directly to the native
/// C++ `FlutterWindow` channel (`com.plantree.app/window_host`) so third-party
/// WndProc subclasses can never block opening or exiting.
class WindowsDesktopLifecycleService implements DesktopLifecycleService {
  static const MethodChannel _windowHostChannel = MethodChannel(
    'com.plantree.app/window_host',
  );
  static const String _trayIconAsset = 'assets/icons/app_tray.ico';
  static const Size _defaultWindowSize = Size(1200, 780);
  static const Size _minimumWindowSize = Size(900, 620);

  wm.Window? _window;

  tray.TrayIcon? _trayIcon;
  tray.Image? _trayImage;
  tray.Menu? _trayMenu;
  tray.MenuItem? _showMenuItem;
  tray.MenuItem? _exitMenuItem;
  tray.ListenerId? _trayListenerId;
  tray.ListenerId? _showItemListenerId;
  tray.ListenerId? _exitItemListenerId;

  Future<void> Function()? _onBeforeExit;
  Future<void> Function()? _closeRequestHandler;
  VoidCallback? _onSystemResume;
  Timer? _startupShowFallbackTimer;
  DesktopStartupPolicy _policy = const DesktopStartupPolicy(
    startMinimized: false,
    trayInitialized: false,
  );
  bool _isInitialized = false;
  bool _isTrayActive = false;
  bool _launchedMinimized = false;
  bool _hasShownInitialWindow = false;
  bool _isExiting = false;
  bool _isCloseRequestPending = false;

  @override
  bool get isDesktopSupported => Platform.isWindows;

  @override
  bool get isTrayActive => _isTrayActive;

  @override
  bool get launchedMinimized => _launchedMinimized;

  @override
  Future<void> initialize({
    required bool startMinimized,
    Future<void> Function()? onBeforeExit,
    VoidCallback? onSystemResume,
  }) async {
    if (_isInitialized || !Platform.isWindows) {
      return;
    }
    _isInitialized = true;
    _launchedMinimized = startMinimized;
    _onBeforeExit = onBeforeExit;
    _onSystemResume = onSystemResume;

    _windowHostChannel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onSystemResume') {
        _onSystemResume?.call();
      } else if (call.method == 'onCloseRequested') {
        await _handleCloseRequested();
      }
      return null;
    });

    _window = await _resolveHostWindow();
    _configureWindow(_window);

    _isTrayActive = _initializeTray();
    _policy = DesktopStartupPolicy(
      startMinimized: startMinimized,
      trayInitialized: _isTrayActive,
    );

    if (_closeRequestHandler != null) {
      await _setNativeCloseRequestHandlerEnabled(true);
    }

    if (_policy.shouldShowWindowOnStart) {
      void ensureShownOnce() {
        if (_hasShownInitialWindow || _isExiting) {
          return;
        }
        _hasShownInitialWindow = true;
        _startupShowFallbackTimer?.cancel();
        _startupShowFallbackTimer = null;
        unawaited(showAndFocusWindow());
      }

      WidgetsBinding.instance.addPostFrameCallback((_) => ensureShownOnce());
      // Safety net: hidden Win32 windows may pause VSync before first frame.
      _startupShowFallbackTimer = Timer(
        const Duration(milliseconds: 120),
        ensureShownOnce,
      );
    }
  }

  @override
  Future<void> setCloseRequestHandler(Future<void> Function()? handler) async {
    if (_isExiting) {
      return;
    }
    _closeRequestHandler = handler;
    if (_isInitialized && Platform.isWindows) {
      await _setNativeCloseRequestHandlerEnabled(handler != null);
    }
  }

  Future<void> _setNativeCloseRequestHandlerEnabled(bool enabled) async {
    final bool? applied = await _windowHostChannel.invokeMethod<bool>(
      'setCloseRequestHandlerEnabled',
      enabled,
    );
    if (applied != true) {
      throw StateError('The Windows close-request handler was not registered.');
    }
  }

  Future<void> _handleCloseRequested() async {
    if (_isExiting || _isCloseRequestPending) {
      return;
    }
    _isCloseRequestPending = true;
    try {
      await _closeRequestHandler?.call();
    } finally {
      _isCloseRequestPending = false;
      if (!_isExiting) {
        try {
          await _windowHostChannel.invokeMethod<bool>('completeCloseRequest');
        } catch (_) {
          // Ignore if window channel is already tearing down.
        }
      }
    }
  }

  Future<wm.Window?> _resolveHostWindow() async {
    try {
      final int? hwnd = await _windowHostChannel.invokeMethod<int>(
        'getWindowHandle',
      );
      if (hwnd != null && hwnd != 0) {
        final wm.Window? host = wm.Window.createWithNativeWindow(
          ffi.Pointer<ffi.Void>.fromAddress(hwnd),
        );
        if (host != null) {
          return host;
        }
      }
    } catch (_) {
      // Fallback to nativeapi's active window lookup below.
    }

    try {
      return wm.WindowManager.instance.getCurrent();
    } catch (_) {
      return null;
    }
  }

  void _configureWindow(wm.Window? window) {
    if (window == null) {
      return;
    }
    try {
      window.title = 'PlanTree';
      window.backgroundColor = AppTokens.crispLight.bgCanvas.toNative();
      window.minimumSize = _minimumWindowSize.toNative();
      window.setSize(_defaultWindowSize.toNative(), false);
      window.center();
    } catch (_) {
      // Non-fatal: keep runner defaults if any native window setter fails.
    }
  }

  bool _initializeTray() {
    try {
      if (!tray.TrayManager.instance.isSupported()) {
        return false;
      }

      final tray.TrayIcon? trayIcon = tray.TrayIcon.create();
      if (trayIcon == null) {
        return false;
      }
      _trayIcon = trayIcon;

      final tray.Image? iconImage = tray.ImageAsset.fromAsset(_trayIconAsset);
      if (iconImage == null) {
        _disposeTray();
        return false;
      }
      _trayImage = iconImage;

      final tray.Menu? menu = tray.Menu.create();
      final tray.MenuItem? showItem = tray.MenuItem.createWithLabelAndType(
        '显示主窗口',
        tray.MenuItemType.normal,
      );
      final tray.MenuItem? exitItem = tray.MenuItem.createWithLabelAndType(
        '退出 PlanTree',
        tray.MenuItemType.normal,
      );
      if (menu == null || showItem == null || exitItem == null) {
        menu?.dispose();
        showItem?.dispose();
        exitItem?.dispose();
        _disposeTray();
        return false;
      }

      _trayMenu = menu;
      _showMenuItem = showItem;
      _exitMenuItem = exitItem;

      _showItemListenerId = showItem.addListener((tray.MenuEvent event) {
        if (event is tray.MenuItemClickedEvent) {
          Timer.run(() => unawaited(showAndFocusWindow()));
        }
      });
      _exitItemListenerId = exitItem.addListener((tray.MenuEvent event) {
        if (event is tray.MenuItemClickedEvent) {
          // Defer disposal outside the native menu item click callback.
          Timer.run(() => unawaited(exitApplication()));
        }
      });

      menu.addItem(showItem);
      menu.addSeparator();
      menu.addItem(exitItem);

      trayIcon.icon = iconImage;
      trayIcon.setTooltip('PlanTree');
      trayIcon.setContextMenu(menu);
      trayIcon.setContextMenuTrigger(tray.ContextMenuTrigger.rightClicked);
      _trayListenerId = trayIcon.addListener((tray.TrayIconEvent event) {
        switch (event) {
          case tray.TrayIconClickedEvent():
          case tray.TrayIconDoubleClickedEvent():
            Timer.run(() => unawaited(showAndFocusWindow()));
          case tray.TrayIconRightClickedEvent():
            break;
        }
      });

      final bool shown = trayIcon.setVisible(true);
      if (!shown) {
        _disposeTray();
        return false;
      }
      return true;
    } catch (_) {
      _disposeTray();
      return false;
    }
  }

  @override
  Future<void> showAndFocusWindow() async {
    if (_isExiting) {
      return;
    }
    try {
      final bool? ok = await _windowHostChannel.invokeMethod<bool>(
        'showAndFocus',
      );
      if (ok == true) {
        return;
      }
    } catch (_) {
      // Fall back to window_manager wrapper below.
    }

    final wm.Window? window = _window ?? await _resolveHostWindow();
    if (window == null) {
      return;
    }
    _window = window;
    if (window.isMinimized) {
      window.restore();
    }
    window.show();
    window.focus();
  }

  @override
  Future<void> hideToTray() async {
    if (!_isTrayActive || _isExiting) {
      return;
    }
    try {
      final bool? ok = await _windowHostChannel.invokeMethod<bool>(
        'hideToTray',
      );
      if (ok == true) {
        return;
      }
    } catch (_) {
      // Fallback below.
    }
    _window?.hide();
  }

  @override
  Future<void> exitApplication() async {
    if (_isExiting) {
      return;
    }
    _isExiting = true;
    _closeRequestHandler = null;
    _startupShowFallbackTimer?.cancel();
    _startupShowFallbackTimer = null;

    // Hard watchdog guarantees shutdown can never hang indefinitely.
    Timer(const Duration(milliseconds: 2200), () => exit(0));

    try {
      await _onBeforeExit
          ?.call()
          .timeout(const Duration(milliseconds: 1500));
    } catch (_) {
      // Proceed with clean shutdown even if a cleanup hook stalls or throws.
    }

    _windowHostChannel.setMethodCallHandler(null);
    try {
      _disposeTray();
    } catch (_) {
      // Never let tray cleanup abort application exit.
    }

    bool nativeQuitSent = false;
    try {
      nativeQuitSent = (await _windowHostChannel
              .invokeMethod<bool>('quitApplication')
              .timeout(const Duration(milliseconds: 400))) ??
          false;
    } catch (_) {
      nativeQuitSent = false;
    }

    if (!nativeQuitSent) {
      exit(0);
    }

    // Secondary safeguard in case any background isolate delays process exit.
    Timer(const Duration(milliseconds: 350), () => exit(0));
  }

  @override
  Future<void> dispose() async {
    _startupShowFallbackTimer?.cancel();
    _startupShowFallbackTimer = null;
    await setCloseRequestHandler(null);
    _windowHostChannel.setMethodCallHandler(null);
    _disposeTray();
    _window?.dispose();
    _window = null;
  }

  void _disposeTray() {
    final tray.ListenerId? trayListenerId = _trayListenerId;
    if (trayListenerId != null) {
      _trayIcon?.removeListener(trayListenerId);
      _trayListenerId = null;
    }

    final tray.ListenerId? showListenerId = _showItemListenerId;
    if (showListenerId != null) {
      _showMenuItem?.removeListener(showListenerId);
      _showItemListenerId = null;
    }

    final tray.ListenerId? exitListenerId = _exitItemListenerId;
    if (exitListenerId != null) {
      _exitMenuItem?.removeListener(exitListenerId);
      _exitItemListenerId = null;
    }

    _trayIcon?.setVisible(false);
    _trayIcon?.setContextMenu(null);
    _trayIcon?.dispose();
    _trayIcon = null;

    _showMenuItem?.dispose();
    _showMenuItem = null;
    _exitMenuItem?.dispose();
    _exitMenuItem = null;
    _trayMenu?.dispose();
    _trayMenu = null;

    _trayImage?.dispose();
    _trayImage = null;
    _isTrayActive = false;
  }
}
