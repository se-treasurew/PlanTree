import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

/// One ticker per drag surface. Speed is in logical pixels per second,
/// independent of scene zoom. A stationary pointer must keep scrolling.
class WorkspaceEdgePan {
  WorkspaceEdgePan(TickerProvider vsync, this._advance) {
    _ticker = vsync.createTicker(_tick);
  }

  final bool Function(Offset delta) _advance;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Offset _velocity = Offset.zero;

  void track(Offset point, Size viewport) {
    _velocity = velocity(point, viewport);
    if (_velocity == Offset.zero) {
      stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  static Offset velocity(Offset point, Size viewport) {
    if (!viewport.contains(point)) return Offset.zero;
    double axis(double value, double length) {
      final band = math.min(32.0, length / 4);
      return (value.clamp(band, length - band) - value) * 12;
    }

    return Offset(
      axis(point.dx, viewport.width),
      axis(point.dy, viewport.height),
    );
  }

  void _tick(Duration elapsed) {
    // Do not jump across several cards after a slow frame or window switch.
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, .04);
    _last = elapsed;
    if (dt > 0 && !_advance(_velocity * dt)) stop();
  }

  /// Restrict automatic layout to the drawing, without snapping a manually
  /// panned camera back to the origin. Free placement can extend the drawing.
  static Offset limit(Offset delta, Rect drawing, Size viewport) => Offset(
    delta.dx.clamp(
      math.min(0.0, viewport.width - drawing.right),
      math.max(0.0, -drawing.left),
    ),
    delta.dy.clamp(
      math.min(0.0, viewport.height - drawing.bottom),
      math.max(0.0, -drawing.top),
    ),
  );

  static void translate(TransformationController camera, Offset delta) {
    final next = camera.value.clone();
    next.setEntry(0, 3, next.entry(0, 3) + delta.dx);
    next.setEntry(1, 3, next.entry(1, 3) + delta.dy);
    camera.value = next;
  }

  void stop() {
    _ticker.stop();
    _last = Duration.zero;
  }

  void dispose() => _ticker.dispose();
}
