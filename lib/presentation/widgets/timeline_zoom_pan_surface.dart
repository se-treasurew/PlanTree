import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Tracks whether a right-button pan just completed so task-block context menus
/// do not accidentally open on mouse release after dragging the timeline.
class TimelineRightDragGuard {
  DateTime? _lastRightDragAt;

  void markRightDragEnded() {
    _lastRightDragAt = DateTime.now();
  }

  bool consumeSuppressed() {
    final DateTime? last = _lastRightDragAt;
    if (last == null) return false;
    _lastRightDragAt = null;
    return DateTime.now().difference(last).inMilliseconds < 120;
  }
}

/// Interactive wrapper providing cursor-anchored mouse-wheel zoom and
/// right-mouse-button vertical drag panning for `00:00–24:00` timelines.
class TimelineZoomPanSurface extends StatefulWidget {
  const TimelineZoomPanSurface({
    super.key,
    required this.enabled,
    required this.onWheelZoom,
    required this.onPanDeltaY,
    required this.child,
    this.rightDragGuard,
  });

  static const double wheelZoomStep = 1.15;
  static const double _panSlop = 4.0;

  final bool enabled;
  final void Function(double zoomFactor, double cursorViewportY) onWheelZoom;
  final ValueChanged<double> onPanDeltaY;
  final TimelineRightDragGuard? rightDragGuard;
  final Widget child;

  @override
  State<TimelineZoomPanSurface> createState() => _TimelineZoomPanSurfaceState();
}

class _TimelineZoomPanSurfaceState extends State<TimelineZoomPanSurface> {
  int? _rightPointerId;
  Offset? _rightDownGlobal;
  double _lastRightGlobalY = 0;
  bool _isPanning = false;

  void _endRightPointer(int pointer) {
    if (_rightPointerId != pointer) return;
    final bool wasPanning = _isPanning;
    _rightPointerId = null;
    _rightDownGlobal = null;
    if (wasPanning) {
      widget.rightDragGuard?.markRightDragEnded();
      if (mounted) setState(() => _isPanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) {
      return widget.child;
    }

    return MouseRegion(
      cursor: _isPanning ? SystemMouseCursors.grabbing : MouseCursor.defer,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: (PointerSignalEvent event) {
          if (event is PointerScrollEvent && event.scrollDelta.dy != 0) {
            GestureBinding.instance.pointerSignalResolver.register(event, (
              PointerSignalEvent resolved,
            ) {
              final PointerScrollEvent s = resolved as PointerScrollEvent;
              final double factor = s.scrollDelta.dy < 0
                  ? TimelineZoomPanSurface.wheelZoomStep
                  : (1.0 / TimelineZoomPanSurface.wheelZoomStep);
              widget.onWheelZoom(factor, s.localPosition.dy);
            });
          }
        },
        onPointerDown: (PointerDownEvent e) {
          if (e.buttons == kSecondaryMouseButton) {
            _rightPointerId = e.pointer;
            _rightDownGlobal = e.position;
            _lastRightGlobalY = e.position.dy;
          }
        },
        onPointerMove: (PointerMoveEvent e) {
          if (e.pointer != _rightPointerId) return;
          if ((e.buttons & kSecondaryMouseButton) == 0) {
            _endRightPointer(e.pointer);
            return;
          }
          if (!_isPanning) {
            final Offset? origin = _rightDownGlobal;
            if (origin == null ||
                (e.position - origin).distance <
                    TimelineZoomPanSurface._panSlop) {
              return;
            }
            setState(() => _isPanning = true);
            _lastRightGlobalY = e.position.dy;
            return;
          }
          final double dy = e.position.dy - _lastRightGlobalY;
          _lastRightGlobalY = e.position.dy;
          if (dy != 0) widget.onPanDeltaY(dy);
        },
        onPointerUp: (PointerUpEvent e) => _endRightPointer(e.pointer),
        onPointerCancel: (PointerCancelEvent e) => _endRightPointer(e.pointer),
        child: widget.child,
      ),
    );
  }
}
