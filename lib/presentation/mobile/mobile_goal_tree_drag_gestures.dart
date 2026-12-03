part of 'mobile_goal_tree_graph_scene.dart';

typedef _CompactDragSource = ({
  TreeGraphNodeLayout node,
  TreeGraphLayoutResult layout,
  double scale,
  Offset translation,
});

/// A blank press stays available to the camera even after the hold deadline.
class _CompactTreeHoldRecognizer extends LongPressGestureRecognizer {
  _CompactTreeHoldRecognizer()
    : super(duration: const Duration(milliseconds: 350));

  late _CompactDragSource? Function(Offset) findSource;
  _CompactDragSource? source;

  @override
  bool isPointerAllowed(PointerDownEvent event) {
    if (state != GestureRecognizerState.ready ||
        !super.isPointerAllowed(event)) {
      return false;
    }
    source = findSource(event.localPosition);
    return source != null;
  }
}

extension _TreeSceneGestures on MobileGoalTreeSceneState {
  Offset _local(Offset global) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(global);

  void _startDrag(TreeGraphNodeLayout source, Offset global) {
    if (_multiplePointers || _pointers.length != 1) return;
    _stopCameraMotion();
    _drag.begin(
      source: source,
      pointer: _local(global),
      viewport: viewport,
      layout: widget.layout,
      tokens: context.tokens,
    );
    unawaited(HapticFeedback.selectionClick());
  }

  void _moveDrag(Offset global) {
    if (_drag.session != null) {
      _drag.move(_local(global), overToolbar: _isOverDetachToolbar(global));
    }
  }

  void _finishDrag(Offset global) {
    if (_drag.session != null) {
      _drag.finish(
        _local(global),
        widget.onReparent,
        overToolbar: _isOverDetachToolbar(global),
      );
    }
  }

  bool _isOverDetachToolbar(Offset global) {
    if (_drag.session?.canDetach != true) return false;
    final RenderObject? target = widget.detachToolbarKey.currentContext
        ?.findRenderObject();
    return target is RenderBox &&
        target.hasSize &&
        (Offset.zero & target.size).contains(target.globalToLocal(global));
  }

  _CompactDragSource? _findCompactSource(Offset point) {
    final TreeGraphNodeLayout? source = _treeDragHit(
      layout: widget.layout,
      viewport: viewport,
      pointer: point,
      touchTargetMin: context.tokens.touchTargetMin,
    );
    if (source == null || source.node.task.granularity == Granularity.year) {
      return null;
    }
    return (
      node: source,
      layout: widget.layout,
      scale: viewport.scale,
      translation: viewport.translation,
    );
  }

  void _startCompactDrag(_CompactDragSource? source, Offset global) {
    if (source == null ||
        !identical(source.layout, widget.layout) ||
        source.scale != viewport.scale ||
        source.translation != viewport.translation) {
      return;
    }
    _startDrag(source.node, global);
  }

  Widget _gestureSurface({required bool detailed, required Widget child}) {
    final DeviceGestureSettings? gestureSettings =
        MediaQuery.maybeGestureSettingsOf(context);
    return Listener(
      onPointerDown: _handlePointerDown,
      onPointerUp: _releasePointer,
      onPointerCancel: (PointerCancelEvent event) {
        _releasePointer(event);
        _drag.cancel();
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (TapUpDetails details) =>
            _handleCanvasTap(details.localPosition, detailed: detailed),
        onScaleStart: (ScaleStartDetails details) {
          if (_drag.session != null) return;
          _stopCameraMotion();
          _lastScalePointerCount = details.pointerCount;
          viewport.startGesture(details.localFocalPoint, details.pointerCount);
        },
        onScaleUpdate: (ScaleUpdateDetails details) {
          if (_drag.session != null) return;
          _lastScalePointerCount = details.pointerCount;
          viewport.updateGesture(
            details.localFocalPoint,
            details.scale,
            details.pointerCount,
          );
        },
        onScaleEnd: (ScaleEndDetails details) {
          viewport.endGesture();
          if (_drag.session != null || _lastScalePointerCount != 1) return;
          final Offset velocity = details.velocity.pixelsPerSecond;
          if (velocity.distance > 220) _startFling(velocity);
        },
        child: RawGestureDetector(
          gestures: <Type, GestureRecognizerFactory>{
            if (!detailed)
              _CompactTreeHoldRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    _CompactTreeHoldRecognizer
                  >(
                    _CompactTreeHoldRecognizer.new,
                    (_CompactTreeHoldRecognizer recognizer) => recognizer
                      ..gestureSettings = gestureSettings
                      ..findSource = _findCompactSource
                      ..onLongPressStart = (LongPressStartDetails details) {
                        _startCompactDrag(
                          recognizer.source,
                          details.globalPosition,
                        );
                      }
                      ..onLongPressMoveUpdate =
                          (LongPressMoveUpdateDetails details) {
                            _moveDrag(details.globalPosition);
                          }
                      ..onLongPressEnd = (LongPressEndDetails details) =>
                          _finishDrag(details.globalPosition),
                  ),
          },
          behavior: HitTestBehavior.opaque,
          child: child,
        ),
      ),
    );
  }
}
