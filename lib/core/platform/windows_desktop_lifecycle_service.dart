import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart' as wm;

import 'desktop_lifecycle_service.dart';

/// Windows implementation of [DesktopLifecycleService].
///
/// Window sizing, monitor centering, minimum bounds (`900×620`), Crisp Light
/// background brush, zero-flash first-frame reveal, `WM_CLOSE` interception,
/// instant `hideForExit`, and clean mutex-releasing shutdown are handled by the
/// native C++ `FlutterWindow` (`com.plantree.app/window_host`).
///
/// `tray_manager` (`cnativeapi`) is deferred post-first-frame on normal launches
/// so GDI+ startup and `Shell_NotifyIconW` IPC never stall initial paint.
class WindowsDesktopLifecycleService implements DesktopLifecycleService {
  static const MethodChannel _windowHostChannel = MethodChannel(
    'com.plantree.app/window_host',
  );
  static const String _trayIconAsset = 'assets/icons/app_tray.ico';

  wm.Window? _window;

  tray.TrayIcon? _trayIcon;
  tray.Image? _trayImage;
  tray.Menu? _trayMenu;
  tray.MenuItem? _showMenuItem;
  tray.MenuItem? _noteMenuItem;
  tray.MenuItem? _exitMenuItem;
  tray.ListenerId? _trayListenerId;
  tray.ListenerId? _showItemListenerId;
  tray.ListenerId? _noteItemListenerId;
  tray.ListenerId? _exitItemListenerId;

  Future<void> Function()? _onBeforeExit;
  Future<void> Function()? _closeRequestHandler;
  VoidCallback? _onSystemResume;
  VoidCallback? _onToggleDesktopNote;
  Future<bool> Function(MethodCall call)? _extraHostMethodHandler;
  Timer? _startupShowFallbackTimer;
  DesktopStartupPolicy _policy = const DesktopStartupPolicy(
    startMinimized: false,
    trayInitialized: false,
  );
  bool _isInitialized = false;
  bool _trayInitAttempted = false;
  bool _isTrayActive = false;
  bool _launchedMinimized = false;
  bool _hasEnsuredInitialShow = false;
  bool _isExiting = false;
  bool _isCloseRequestPending = false;

  @override
  bool get isDesktopSupported => Platform.isWindows;

  @override
  bool get isTrayActive => _isTrayActive;

  @override
  bool get launchedMinimized => _launchedMinimized;

  /// Registers an auxiliary handler for desktop-note events sent over the
  /// shared `com.plantree.app/window_host` channel.
  void setExtraHostMethodHandler(
    Future<bool> Function(MethodCall call)? handler,
  ) {
    _extraHostMethodHandler = handler;
  }

  @override
  Future<void> initialize({
    required bool startMinimized,
    Future<void> Function()? onBeforeExit,
    VoidCallback? onSystemResume,
    VoidCallback? onToggleDesktopNote,
  }) async {
    if (_isInitialized || !Platform.isWindows) {
      return;
    }
    _isInitialized = true;
    _launchedMinimized = startMinimized;
    _onBeforeExit = onBeforeExit;
    _onSystemResume = onSystemResume;
    _onToggleDesktopNote = onToggleDesktopNote;

    _windowHostChannel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onSystemResume') {
        _onSystemResume?.call();
      } else if (call.method == 'onCloseRequested') {
        await _handleCloseRequested();
      } else if (_extraHostMethodHandler != null) {
        await _extraHostMethodHandler!(call);
      }
      return null;
    });

    if (_closeRequestHandler != null) {
      await _setNativeCloseRequestHandlerEnabled(true);
    }

    if (startMinimized) {
      // `--minimized` must know whether tray initialization succeeded before
      // deciding to stay hidden or fall back to showing the main window.
      _ensureTrayInitializedSync();
      _policy = DesktopStartupPolicy(
        startMinimized: true,
        trayInitialized: _isTrayActive,
      );
      if (_policy.shouldShowWindowOnStart) {
        _scheduleInitialWindowSafetyNet();
      }
      return;
    }

    // Normal launch: C++ reveals the centered window on the first rendered
    // Flutter frame (`SetNextFrameCallback`). Defer tray creation until right
    // after first frame so GDI+ and explorer.exe IPC never delay startup paint.
    _policy = const DesktopStartupPolicy(
      startMinimized: false,
      trayInitialized: false,
    );
    _scheduleInitialWindowSafetyNet();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Timer.run(() {
        if (!_isExiting) {
          _ensureTrayInitializedSync();
        }
      });
    });
  }

  void _scheduleInitialWindowSafetyNet() {
    void ensureShownOnce() {
      if (_hasEnsuredInitialShow || _isExiting) {
        return;
      }
      _hasEnsuredInitialShow = true;
      _startupShowFallbackTimer?.cancel();
      _startupShowFallbackTimer = null;
      unawaited(_ensureNativeInitialWindowShown());
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => ensureShownOnce());
    _startupShowFallbackTimer = Timer(
      const Duration(milliseconds: 60),
      ensureShownOnce,
    );
  }

  Future<void> _ensureNativeInitialWindowShown() async {
    if (_isExiting) {
      return;
    }
    try {
      final bool? ok = await _windowHostChannel.invokeMethod<bool>(
        'ensureInitialWindowShown',
      );
      if (ok == true) {
        return;
      }
    } catch (_) {
      // Fall back to explicit show below.
    }
    await showAndFocusWindow();
  }

  @override
  Future<void> ensureTrayReady() async {
    if (!_isInitialized || _isExiting || !Platform.isWindows) {
      return;
    }
    _ensureTrayInitializedSync();
  }

  void _ensureTrayInitializedSync() {
    if (_trayInitAttempted || _isExiting) {
      return;
    }
    _trayInitAttempted = true;
    _isTrayActive = _initializeTray();
    _policy = DesktopStartupPolicy(
      startMinimized: _launchedMinimized,
      trayInitialized: _isTrayActive,
    );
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
      final tray.MenuItem? noteItem = tray.MenuItem.createWithLabelAndType(
        '显示/隐藏桌面便笺',
        tray.MenuItemType.normal,
      );
      final tray.MenuItem? exitItem = tray.MenuItem.createWithLabelAndType(
        '退出 PlanTree',
        tray.MenuItemType.normal,
      );
      if (menu == null ||
          showItem == null ||
          noteItem == null ||
          exitItem == null) {
        menu?.dispose();
        showItem?.dispose();
        noteItem?.dispose();
        exitItem?.dispose();
        _disposeTray();
        return false;
      }

      _trayMenu = menu;
      _showMenuItem = showItem;
      _noteMenuItem = noteItem;
      _exitMenuItem = exitItem;

      _showItemListenerId = showItem.addListener((tray.MenuEvent event) {
        if (event is tray.MenuItemClickedEvent) {
          Timer.run(() => unawaited(showAndFocusWindow()));
        }
      });
      _noteItemListenerId = noteItem.addListener((tray.MenuEvent event) {
        if (event is tray.MenuItemClickedEvent) {
          Timer.run(() => _onToggleDesktopNote?.call());
        }
      });
      _exitItemListenerId = exitItem.addListener((tray.MenuEvent event) {
        if (event is tray.MenuItemClickedEvent) {
          // Defer disposal outside the native menu item click callback.
          Timer.run(() => unawaited(exitApplication()));
        }
      });

      menu.addItem(showItem);
      menu.addItem(noteItem);
      menu.addSeparator();
      menu.addItem(exitItem);

      // Set tooltip & menu BEFORE assigning icon so cnativeapi packs the
      // tooltip into the single Shell_NotifyIconW(NIM_ADD) IPC instead of
      // issuing a redundant follow-up NIM_MODIFY IPC.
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

      trayIcon.icon = iconImage;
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
    await ensureTrayReady();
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
    Timer(const Duration(milliseconds: 1800), () => exit(0));

    // Hide the main window immediately (0ms perceived close latency) while
    // keeping the single-instance mutex until SQLite closes cleanly below.
    try {
      await _windowHostChannel
          .invokeMethod<bool>('hideForExit')
          .timeout(const Duration(milliseconds: 100));
    } catch (_) {
      // Continue clean shutdown even if channel fails.
    }

    try {
      await _onBeforeExit
          ?.call()
          .timeout(const Duration(milliseconds: 1000));
    } catch (_) {
      // Proceed with clean shutdown even if a cleanup hook stalls or throws.
    }

    _windowHostChannel.setMethodCallHandler(null);
    try {
      _disposeTray();
    } catch (_) {
      // Never let tray cleanup abort application exit.
    }
    try {
      _window?.dispose();
      _window = null;
    } catch (_) {
      // Ignore fallback wrapper cleanup errors.
    }

    bool nativeQuitSent = false;
    try {
      nativeQuitSent = (await _windowHostChannel
              .invokeMethod<bool>('quitApplication')
              .timeout(const Duration(milliseconds: 300))) ??
          false;
    } catch (_) {
      nativeQuitSent = false;
    }

    if (!nativeQuitSent) {
      exit(0);
    }

    // Secondary safeguard in case any background isolate delays process exit.
    Timer(const Duration(milliseconds: 300), () => exit(0));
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

    final tray.ListenerId? noteListenerId = _noteItemListenerId;
    if (noteListenerId != null) {
      _noteMenuItem?.removeListener(noteListenerId);
      _noteItemListenerId = null;
    }

    final tray.ListenerId? exitListenerId = _exitItemListenerId;
    if (exitListenerId != null) {
      _exitMenuItem?.removeListener(exitListenerId);
      _exitItemListenerId = null;
    }

    // Directly dispose TrayIcon (runs a single Shell_NotifyIconW NIM_DELETE)
    // without calling setVisible(false) first, saving a redundant explorer IPC.
    _trayIcon?.setContextMenu(null);
    _trayIcon?.dispose();
    _trayIcon = null;

    _showMenuItem?.dispose();
    _showMenuItem = null;
    _noteMenuItem?.dispose();
    _noteMenuItem = null;
    _exitMenuItem?.dispose();
    _exitMenuItem = null;
    _trayMenu?.dispose();
    _trayMenu = null;

    _trayImage?.dispose();
    _trayImage = null;
    _isTrayActive = false;
  }
}
