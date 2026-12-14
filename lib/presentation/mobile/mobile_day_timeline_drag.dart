part of 'mobile_day_timeline.dart';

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

  factory _TimelineDrag.create(
    LongPressStartDetails details,
    double pixelsPerMinute,
  ) => _TimelineDrag(
    _DragMode.create,
    details.globalPosition.dy,
    anchor: _layout.minuteFromOffsetY(
      details.localPosition.dy,
      pixelsPerMinute: pixelsPerMinute,
    ),
  );

  final _DragMode mode;
  final double originY;
  final double anchor;
  final TaskItem? task;

  TimelineSlotRange? rangeAt(double globalY, double pixelsPerMinute) {
    final double minuteDelta = (globalY - originY) / pixelsPerMinute;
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

mixin _TimelineInput on ConsumerState<MobileDayTimeline> {
  _TimelineZoom _zoom = _TimelineZoom.standard;
  double get _pixelsPerMinute => _zoom.ppm;
  String? _selectedId;
  _TimelineDrag? _drag;
  TimelineSlotRange? _preview;

  void _create(TimelineSlotRange range) =>
      widget.onCreate(range.startMinute, range.endMinute);

  void _createAt(double localY) {
    if (_drag != null) return;
    _create(
      _layout.computeDropSchedule(
        snappedStartMinute: _layout.snapFloorMinute(
          _layout.minuteFromOffsetY(localY, pixelsPerMinute: _pixelsPerMinute),
        ),
      ),
    );
  }

  void _select(TaskItem task) {
    if (_drag == null) setState(() => _selectedId = task.id);
  }

  void _beginResize(TaskItem task, bool start, double dy) => _begin(
    _TimelineDrag(
      start ? _DragMode.resizeStart : _DragMode.resizeEnd,
      dy,
      task: task,
    ),
  );

  void _begin(_TimelineDrag drag) {
    if (_drag != null) return;
    setState(() {
      _drag = drag;
      _selectedId = drag.task?.id;
    });
  }

  void _move(double globalY) {
    final _TimelineDrag? drag = _drag;
    if (drag == null) return;
    final TimelineSlotRange? next = drag.rangeAt(globalY, _pixelsPerMinute);
    if (next != _preview) setState(() => _preview = next);
  }

  void _cancel() {
    if (_drag == null) return;
    setState(() {
      _drag = null;
      _preview = null;
    });
  }

  void _finish() {
    final _TimelineDrag? drag = _drag;
    final TimelineSlotRange? range = _preview;
    _cancel();
    if (drag == null || range == null) return;
    final TaskItem? task = drag.task;
    if (task == null) {
      _create(range);
    } else if (range.startMinute != task.startMinute ||
        range.endMinute != task.endMinute) {
      // Send the original task snapshot so the caller can reject stale edits.
      widget.onSchedule(task, range.startMinute, range.endMinute);
    }
  }
}
