import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_bounds_store.dart';
import 'desktop_note_service.dart';

/// Windows implementation of [DesktopNoteService] communicating over the
/// native `com.plantree.app/window_host` channel managed by `FlutterWindow`,
/// which bridges snapshots and actions to the isolated `--desktop-note` child
/// process over `WM_COPYDATA`.
class WindowsDesktopNoteService implements DesktopNoteService {
  static const MethodChannel _windowHostChannel = MethodChannel(
    'com.plantree.app/window_host',
  );

  Future<void> Function(Map<Object?, Object?> payload)? _onAction;
  void Function(int x, int y, int width, int height)? _onBoundsChanged;
  VoidCallback? _onClientReady;

  @override
  bool get isSupported => Platform.isWindows;

  @override
  void setCallbacks({
    Future<void> Function(Map<Object?, Object?> payload)? onAction,
    void Function(int x, int y, int width, int height)? onBoundsChanged,
    VoidCallback? onClientReady,
  }) {
    _onAction = onAction;
    _onBoundsChanged = onBoundsChanged;
    _onClientReady = onClientReady;
  }

  /// Dispatches incoming desktop-note events routed from
  /// `WindowsDesktopLifecycleService`'s shared `window_host` channel handler.
  Future<bool> handleHostMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onDesktopNoteActionJson':
        final Object? args = call.arguments;
        if (args is String && args.isNotEmpty) {
          try {
            final Object? decoded = jsonDecode(args);
            if (decoded is Map<Object?, Object?>) {
              await _onAction?.call(decoded);
            }
          } catch (_) {
            // Ignore malformed IPC payloads safely.
          }
        }
        return true;
      case 'onDesktopNoteAction':
        final Object? args = call.arguments;
        if (args is Map<Object?, Object?>) {
          await _onAction?.call(args);
        }
        return true;
      case 'onDesktopNoteBoundsChanged':
        final Object? args = call.arguments;
        if (args is Map<Object?, Object?>) {
          final int x = (args['x'] as num?)?.toInt() ?? 0;
          final int y = (args['y'] as num?)?.toInt() ?? 0;
          final int width = (args['width'] as num?)?.toInt() ?? 320;
          final int height = (args['height'] as num?)?.toInt() ?? 440;
          _onBoundsChanged?.call(x, y, width, height);
        }
        return true;
      case 'onDesktopNoteReady':
        _onClientReady?.call();
        return true;
      default:
        return false;
    }
  }

  @override
  Future<bool> openOrShow({
    required DesktopNoteWindowState windowState,
    required bool alwaysOnTop,
    required bool locked,
    required DesktopNoteSnapshot snapshot,
    bool activateOnOpen = true,
  }) async {
    if (!Platform.isWindows) {
      return false;
    }
    try {
      final bool? ok = await _windowHostChannel.invokeMethod<bool>(
        'openDesktopNote',
        <String, Object?>{
          'hasPosition': windowState.hasPosition,
          'x': windowState.x,
          'y': windowState.y,
          'width': windowState.width,
          'height': windowState.height,
          'alwaysOnTop': alwaysOnTop,
          'locked': locked,
          'opacityPercent': windowState.opacityPercent,
          'activateOnOpen': activateOnOpen,
          'snapshotJson': jsonEncode(snapshot.toMap()),
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> hide() async {
    if (!Platform.isWindows) {
      return;
    }
    try {
      await _windowHostChannel.invokeMethod<bool>('hideDesktopNote');
    } catch (_) {
      // Ignore if host window is already closing.
    }
  }

  @override
  Future<void> updateWindowStyle({
    required bool alwaysOnTop,
    required bool locked,
    required int opacityPercent,
  }) async {
    if (!Platform.isWindows) {
      return;
    }
    try {
      await _windowHostChannel.invokeMethod<bool>(
        'updateDesktopNoteWindow',
        <String, Object?>{
          'alwaysOnTop': alwaysOnTop,
          'locked': locked,
          'opacityPercent': opacityPercent,
        },
      );
    } catch (_) {
      // Ignore if note window is not active.
    }
  }

  @override
  Future<void> resizeWidth(int widthDp, {bool anchorNearestEdge = true}) async {
    if (!Platform.isWindows) {
      return;
    }
    try {
      await _windowHostChannel.invokeMethod<bool>(
        'resizeDesktopNoteWidth',
        <String, Object?>{
          'width': widthDp,
          'anchorNearestEdge': anchorNearestEdge,
        },
      );
    } catch (_) {
      // Ignore if note window is not active.
    }
  }

  @override
  Future<void> pushSnapshot(DesktopNoteSnapshot snapshot) async {
    if (!Platform.isWindows) {
      return;
    }
    try {
      await _windowHostChannel.invokeMethod<bool>(
        'pushDesktopNoteSnapshot',
        jsonEncode(snapshot.toMap()),
      );
    } catch (_) {
      // Ignore if note window is not active.
    }
  }
}
