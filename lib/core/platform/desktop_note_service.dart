import 'package:flutter/foundation.dart';

import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_bounds_store.dart';

/// Platform boundary controlling the secondary Desktop Today Note window.
abstract class DesktopNoteService {
  bool get isSupported;

  void setCallbacks({
    Future<void> Function(Map<Object?, Object?> payload)? onAction,
    void Function(int x, int y, int width, int height)? onBoundsChanged,
    VoidCallback? onClientReady,
  });

  Future<bool> openOrShow({
    required DesktopNoteWindowState windowState,
    required bool alwaysOnTop,
    required bool locked,
    required DesktopNoteSnapshot snapshot,
    bool activateOnOpen = true,
  });

  Future<void> hide();

  Future<void> updateWindowStyle({
    required bool alwaysOnTop,
    required bool locked,
    required int opacityPercent,
  });

  Future<void> resizeWidth(int widthDp, {bool anchorNearestEdge = true});

  Future<void> pushSnapshot(DesktopNoteSnapshot snapshot);
}

class NoopDesktopNoteService implements DesktopNoteService {
  @override
  bool get isSupported => false;

  @override
  void setCallbacks({
    Future<void> Function(Map<Object?, Object?> payload)? onAction,
    void Function(int x, int y, int width, int height)? onBoundsChanged,
    VoidCallback? onClientReady,
  }) {}

  @override
  Future<bool> openOrShow({
    required DesktopNoteWindowState windowState,
    required bool alwaysOnTop,
    required bool locked,
    required DesktopNoteSnapshot snapshot,
    bool activateOnOpen = true,
  }) async =>
      false;

  @override
  Future<void> hide() async {}

  @override
  Future<void> updateWindowStyle({
    required bool alwaysOnTop,
    required bool locked,
    required int opacityPercent,
  }) async {}

  @override
  Future<void> resizeWidth(int widthDp, {bool anchorNearestEdge = true}) async {}

  @override
  Future<void> pushSnapshot(DesktopNoteSnapshot snapshot) async {}
}
