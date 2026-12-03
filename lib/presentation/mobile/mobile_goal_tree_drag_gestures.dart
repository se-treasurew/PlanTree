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

extension _TreeSceneGestures on _MobileGoalTreeSceneState {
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
        onTapUp: detailed
            ? null
            : (TapUpDetails details) => _selectAt(details.localPosition),
        onScaleStart: (ScaleStartDetails details) {
          if (_drag.session != null) return;
          viewport.startGesture(details.localFocalPoint, details.pointerCount);
        },
        onScaleUpdate: (ScaleUpdateDetails details) {
          if (_drag.session != null) return;
          viewport.updateGesture(
            details.localFocalPoint,
            details.scale,
            details.pointerCount,
          );
        },
        onScaleEnd: (_) => viewport.endGesture(),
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
