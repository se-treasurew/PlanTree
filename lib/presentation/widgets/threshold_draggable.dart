import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Mutable holder capturing the pointer's vertical offset inside a dragged
/// timeline block without triggering widget rebuilds on pointer down.
class DragGrabOffset {
  double localY = 0.0;
}

/// Coordinates drag cancellation via `Esc` or right-click during an active
/// timeline drag so accidental grabs can be aborted cleanly before release.
class TimelineDragCancelController {
  TimelineDragCancelController({this.cancelOnSecondaryClick = true});

  final bool cancelOnSecondaryClick;
  bool _active = false;
  bool _cancelled = false;
  VoidCallback? _onCancelled;

  bool get isActive => _active;
  bool get isCancelled => _cancelled;

  void beginDrag({VoidCallback? onCancelled}) {
    _cancelled = false;
    _onCancelled = onCancelled;
    if (!_active) {
      _active = true;
      HardwareKeyboard.instance.addHandler(_handleKeyEvent);
      if (cancelOnSecondaryClick) {
        GestureBinding.instance.pointerRouter.addGlobalRoute(
          _handlePointerEvent,
        );
      }
    }
  }

  void cancel() {
    if (!_active || _cancelled) {
      return;
    }
    _cancelled = true;
    _detachListeners();
    _onCancelled?.call();
  }

  /// Consumes whether the current drag was cancelled and clears drag tracking.
  bool consumeCancelled() {
    final bool wasCancelled = _cancelled;
    endDrag();
    return wasCancelled;
  }

  void endDrag() {
    _detachListeners();
    _cancelled = false;
    _onCancelled = null;
  }

  void dispose() {
    endDrag();
  }

  void _detachListeners() {
    if (!_active) {
      return;
    }
    _active = false;
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    if (cancelOnSecondaryClick) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(
        _handlePointerEvent,
      );
    }
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      cancel();
      return true;
    }
    return false;
  }

  void _handlePointerEvent(PointerEvent event) {
    if (event is PointerDownEvent &&
        (event.buttons & kSecondaryMouseButton) != 0) {
      cancel();
    }
  }
}

/// Drop-in replacement for [Draggable] that requires intentional pointer travel
/// beyond [dragSlop] pixels before initiating a drag, preventing hair-trigger
/// misdrags during normal clicks and minor mouse jitter.
class ThresholdDraggable<T extends Object> extends Draggable<T> {
  const ThresholdDraggable({
    super.key,
    required super.child,
    required super.feedback,
    super.data,
    super.axis,
    super.childWhenDragging,
    super.feedbackOffset,
    super.dragAnchorStrategy,
    super.maxSimultaneousDrags,
    super.onDragStarted,
    super.onDragUpdate,
    super.onDraggableCanceled,
    super.onDragEnd,
    super.onDragCompleted,
    super.ignoringFeedbackSemantics,
    super.ignoringFeedbackPointer,
    super.allowedButtonsFilter,
    super.hitTestBehavior,
    super.rootOverlay,
    this.dragSlop = defaultDragSlop,
  });

  static const double defaultDragSlop = 12.0;

  final double dragSlop;

  @override
  MultiDragGestureRecognizer createRecognizer(
    GestureMultiDragStartCallback onStart,
  ) {
    return _ThresholdMultiDragGestureRecognizer(
      slop: dragSlop,
      allowedButtonsFilter: allowedButtonsFilter,
    )..onStart = onStart;
  }
}

class _ThresholdMultiDragGestureRecognizer extends MultiDragGestureRecognizer {
  _ThresholdMultiDragGestureRecognizer({
    required this.slop,
    super.allowedButtonsFilter,
  }) : super(debugOwner: null);

  final double slop;

  @override
  MultiDragPointerState createNewPointerState(PointerDownEvent event) {
    return _ThresholdPointerState(
      event.position,
      slop,
      event.kind,
      gestureSettings,
    );
  }

  @override
  String get debugDescription => 'threshold multidrag';
}

class _ThresholdPointerState extends MultiDragPointerState {
  _ThresholdPointerState(
    super.initialPosition,
    this.slop,
    super.kind,
    super.gestureSettings,
  );

  final double slop;

  @override
  void checkForResolutionAfterMove() {
    assert(pendingDelta != null);
    if (pendingDelta!.distance > slop) {
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void accepted(GestureMultiDragStartCallback starter) {
    starter(initialPosition);
  }
}
