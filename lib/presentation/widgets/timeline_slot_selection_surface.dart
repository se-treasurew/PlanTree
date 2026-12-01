import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Deterministic primary-button tap & vertical drag-select surface for blank
/// timeline tracks.
///
/// Uses a single [OneSequenceGestureRecognizer] instead of competing `onTapUp`
/// and `onVerticalDrag` recognizers so:
/// 1) exact `PointerDown` Y is preserved (never shifted by `DragStartBehavior.start`);
/// 2) diagonal, fast single-frame, or low-zoom drags never fall back to a
///    30-minute tap;
/// 3) `PointerUp` final Y is always honored; and
/// 4) `Esc` or secondary-button press aborts an in-progress selection cleanly.
class TimelineSlotSelectionSurface extends StatelessWidget {
  const TimelineSlotSelectionSurface({
    super.key,
    required this.onBlankTap,
    required this.onDragSelectUpdate,
    required this.onDragSelectEnd,
    required this.onDragSelectCancel,
    this.onHoverLocalY,
    this.onHoverExit,
    this.cursor = MouseCursor.defer,
    this.child,
  });

  static const double mouseDragThreshold = 4.0;
  static const double touchDragThreshold = 8.0;

  final ValueChanged<double> onBlankTap;
  final void Function(double anchorLocalY, double currentLocalY)
      onDragSelectUpdate;
  final void Function(double anchorLocalY, double endLocalY) onDragSelectEnd;
  final VoidCallback onDragSelectCancel;
  final ValueChanged<double>? onHoverLocalY;
  final VoidCallback? onHoverExit;
  final MouseCursor cursor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    Widget detector = RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        _TimelineSlotSelectionRecognizer:
            GestureRecognizerFactoryWithHandlers<_TimelineSlotSelectionRecognizer>(
          () => _TimelineSlotSelectionRecognizer(),
          (_TimelineSlotSelectionRecognizer instance) {
            instance
              ..onBlankTap = onBlankTap
              ..onDragSelectUpdate = onDragSelectUpdate
              ..onDragSelectEnd = onDragSelectEnd
              ..onDragSelectCancel = onDragSelectCancel;
          },
        ),
      },
      child: child ?? const SizedBox.expand(),
    );

    if (onHoverLocalY != null ||
        onHoverExit != null ||
        cursor != MouseCursor.defer) {
      detector = MouseRegion(
        cursor: cursor,
        onHover: onHoverLocalY == null
            ? null
            : (PointerHoverEvent e) => onHoverLocalY!(e.localPosition.dy),
        onExit: onHoverExit == null ? null : (_) => onHoverExit!(),
        child: detector,
      );
    }
    return detector;
  }
}

class _TimelineSlotSelectionRecognizer extends OneSequenceGestureRecognizer {
  _TimelineSlotSelectionRecognizer()
      : super(allowedButtonsFilter: (int buttons) => buttons == kPrimaryButton);

  ValueChanged<double>? onBlankTap;
  void Function(double anchorLocalY, double currentLocalY)? onDragSelectUpdate;
  void Function(double anchorLocalY, double endLocalY)? onDragSelectEnd;
  VoidCallback? onDragSelectCancel;

  int? _activePointer;
  double _downLocalY = 0;
  double _lastLocalY = 0;
  double _maxDeltaY = 0;
  double _dragThreshold = TimelineSlotSelectionSurface.mouseDragThreshold;
  bool _isDragging = false;
  bool _aborted = false;
  bool _keyHandlerAttached = false;

  @override
  String get debugDescription => 'timeline slot selection';

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_activePointer != null) {
      return;
    }
    super.addAllowedPointer(event);
    _activePointer = event.pointer;
    _downLocalY = event.localPosition.dy;
    _lastLocalY = event.localPosition.dy;
    _maxDeltaY = 0;
    _isDragging = false;
    _aborted = false;
    _dragThreshold = (event.kind == PointerDeviceKind.mouse ||
            event.kind == PointerDeviceKind.trackpad)
        ? TimelineSlotSelectionSurface.mouseDragThreshold
        : TimelineSlotSelectionSurface.touchDragThreshold;
    _attachKeyHandler();
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _activePointer) {
      return;
    }
    if (event is PointerMoveEvent) {
      if ((event.buttons & kSecondaryMouseButton) != 0) {
        _abortSelection();
        return;
      }
      if (_aborted) {
        return;
      }
      if ((event.buttons & kPrimaryButton) == 0) {
        _cancelAndStop(event.pointer);
        return;
      }
      _lastLocalY = event.localPosition.dy;
      final double dy = (_lastLocalY - _downLocalY).abs();
      if (dy > _maxDeltaY) {
        _maxDeltaY = dy;
      }
      if (!_isDragging && _maxDeltaY >= _dragThreshold) {
        _isDragging = true;
        resolve(GestureDisposition.accepted);
        onDragSelectUpdate?.call(_downLocalY, _lastLocalY);
      } else if (_isDragging) {
        onDragSelectUpdate?.call(_downLocalY, _lastLocalY);
      }
    } else if (event is PointerUpEvent) {
      final double anchorY = _downLocalY;
      final double endY = event.localPosition.dy;
      final double finalDeltaY = (endY - anchorY).abs();
      final bool wasAborted = _aborted;
      final bool wasDrag = _isDragging ||
          _maxDeltaY >= _dragThreshold ||
          finalDeltaY >= _dragThreshold;
      resolve(wasAborted ? GestureDisposition.rejected : GestureDisposition.accepted);
      _resetState();
      stopTrackingPointer(event.pointer);
      if (wasAborted) {
        onDragSelectCancel?.call();
        return;
      }
      if (wasDrag) {
        onDragSelectEnd?.call(anchorY, endY);
      } else {
        onBlankTap?.call(anchorY);
      }
    } else if (event is PointerCancelEvent) {
      _cancelAndStop(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) {
    if (pointer == _activePointer) {
      final bool hadDrag = _isDragging;
      _resetState();
      stopTrackingPointer(pointer);
      if (hadDrag) {
        onDragSelectCancel?.call();
      }
    }
    super.rejectGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _detachKeyHandler();
  }

  @override
  void dispose() {
    _detachKeyHandler();
    super.dispose();
  }

  void _abortSelection() {
    if (_aborted) {
      return;
    }
    _aborted = true;
    _isDragging = false;
    _detachKeyHandler();
    onDragSelectCancel?.call();
  }

  void _cancelAndStop(int pointer) {
    final bool hadDrag = _isDragging;
    _resetState();
    stopTrackingPointer(pointer);
    if (hadDrag) {
      onDragSelectCancel?.call();
    }
  }

  void _resetState() {
    _activePointer = null;
    _isDragging = false;
    _aborted = false;
    _maxDeltaY = 0;
    _detachKeyHandler();
  }

  void _attachKeyHandler() {
    if (_keyHandlerAttached) {
      return;
    }
    _keyHandlerAttached = true;
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  void _detachKeyHandler() {
    if (!_keyHandlerAttached) {
      return;
    }
    _keyHandlerAttached = false;
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _activePointer != null) {
      _abortSelection();
      return true;
    }
    return false;
  }
}
