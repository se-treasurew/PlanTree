part of 'mobile_day_timeline.dart';

const double _pixelsPerMinute = 2;
const TimelineLayoutService _layout = TimelineLayoutService();

Map<Type, GestureRecognizerFactory> _blankTimelineGestures(
  BuildContext context,
  ValueChanged<double>? onTap,
  ValueChanged<LongPressStartDetails> onHold,
  ValueChanged<double> onMove,
  VoidCallback onFinish,
) {
  if (onTap == null) return const <Type, GestureRecognizerFactory>{};
  final DeviceGestureSettings? settings = MediaQuery.maybeGestureSettingsOf(
    context,
  );
  return <Type, GestureRecognizerFactory>{
    TapGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (TapGestureRecognizer recognizer) => recognizer
            ..gestureSettings = settings
            ..onTapUp = (TapUpDetails details) =>
                onTap(details.localPosition.dy),
        ),
    LongPressGestureRecognizer:
        GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
            duration: const Duration(milliseconds: 250),
          ),
          (LongPressGestureRecognizer recognizer) => recognizer
            ..gestureSettings = settings
            ..onLongPressStart = onHold
            ..onLongPressUp = onFinish
            ..onLongPressMoveUpdate = (LongPressMoveUpdateDetails details) =>
                onMove(details.globalPosition.dy),
        ),
  };
}

enum _DragMode { create, move, resizeStart, resizeEnd }

class _TimelineDrag {
  const _TimelineDrag(this.mode, this.originY, {this.anchor = 0, this.task});

  factory _TimelineDrag.create(LongPressStartDetails details) => _TimelineDrag(
    _DragMode.create,
    details.globalPosition.dy,
    anchor: _layout.minuteFromOffsetY(
      details.localPosition.dy,
      pixelsPerMinute: _pixelsPerMinute,
    ),
  );

  final _DragMode mode;
  final double originY;
  final double anchor;
  final TaskItem? task;

  TimelineSlotRange? rangeAt(double globalY) {
    final double minuteDelta = (globalY - originY) / _pixelsPerMinute;
    if (minuteDelta.abs() < TimelineLayoutService.snapStepMinutes / 2) {
      return null;
    }

    final TaskItem? existing = task;
    if (existing == null) {
      return _layout.computeDragCreateRange(
        anchorMinute: _layout.snapFloorMinute(anchor),
        currentMinute: _layout.snapMinute(anchor + minuteDelta),
      );
    }

    final int start = existing.startMinute!;
    final int end = existing.endMinute!;
    return switch (mode) {
      _DragMode.create => null,
      _DragMode.move => _layout.computeMoveSchedule(
        targetStartMinute: _layout.snapMinute(start + minuteDelta),
        originalDurationMinutes: end - start,
      ),
      _DragMode.resizeStart => _layout.computeResizeTop(
        originalStartMinute: start,
        originalEndMinute: end,
        snappedNewStartMinute: _layout.snapMinute(start + minuteDelta),
      ),
      _DragMode.resizeEnd => _layout.computeResizeBottom(
        originalStartMinute: start,
        originalEndMinute: end,
        snappedNewEndMinute: _layout.snapMinute(end + minuteDelta),
      ),
    };
  }
}
