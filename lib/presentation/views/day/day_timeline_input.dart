part of 'day_timeline_pane.dart';

/// Owns transient preview state, pointer gestures and the scroll controller.
mixin _DayTimelineInput on State<DayTimelinePane> {
  late final ScrollController _scrollController;
  final GlobalKey _trackKey = GlobalKey();
  final TimelineRightDragGuard _rightDragGuard = TimelineRightDragGuard();
  final TimelineDragCancelController _dragCancelController =
      TimelineDragCancelController();

  double _pixelsPerMinute = DayTimelinePane.pixelsPerMinute;
  double _lastViewportHeight = 400.0;
  TimelineSlotRange? _dropPreview;
  TimelineSlotRange? _dragCreatePreview;
  String? _resizingTaskId;
  TimelineSlotRange? _resizePreviewRange;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController(
      initialScrollOffset:
          TimelineLayoutService.defaultScrollMinute *
          DayTimelinePane.pixelsPerMinute,
    );
  }

  @override
  void didUpdateWidget(covariant DayTimelinePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.zoomPanEnabled && !widget.zoomPanEnabled) {
      _pixelsPerMinute = DayTimelinePane.pixelsPerMinute;
    }
  }

  @override
  void dispose() {
    _dragCancelController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _applyZoom(double factor, double cursorViewportY) {
    final double currentOffset = _scrollController.hasClients
        ? _scrollController.offset
        : 0.0;
    final TimelineZoomResult next = widget.layoutService
        .computeCursorAnchoredZoom(
          currentPpm: _pixelsPerMinute,
          zoomFactor: factor,
          minPpm: DayTimelinePane.minPixelsPerMinute,
          maxPpm: DayTimelinePane.maxPixelsPerMinute,
          currentScrollOffset: currentOffset,
          cursorViewportY: cursorViewportY,
          verticalPadding: DayTimelinePane.verticalPadding,
          viewportHeight: _lastViewportHeight,
        );
    setState(() => _pixelsPerMinute = next.pixelsPerMinute);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        final double max = _scrollController.position.maxScrollExtent;
        _scrollController.jumpTo(next.scrollOffset.clamp(0.0, max));
      }
    });
  }

  void _panByDeltaY(double dy) {
    if (!_scrollController.hasClients) return;
    final double max = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo((_scrollController.offset - dy).clamp(0.0, max));
  }

  void _resetZoomAndPosition() {
    setState(() => _pixelsPerMinute = DayTimelinePane.pixelsPerMinute);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        final double max = _scrollController.position.maxScrollExtent;
        const double target =
            TimelineLayoutService.defaultScrollMinute *
            DayTimelinePane.pixelsPerMinute;
        _scrollController.jumpTo(target.clamp(0.0, max));
      }
    });
  }

  double _trackLocalDy(Offset globalOffset) {
    final RenderBox? box =
        _trackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) {
      return 0;
    }
    return box.globalToLocal(globalOffset).dy - DayTimelinePane.verticalPadding;
  }

  TimelineSlotRange _computeDropRange(
    TaskDragData dragData,
    Offset globalOffset,
  ) {
    final TaskItem task = dragData.task;
    if (dragData.fromTimeline && task.isScheduled) {
      final double grabY = dragData.grabOffset?.localY ?? 0.0;
      final double rawMin = widget.layoutService.minuteFromOffsetY(
        _trackLocalDy(globalOffset) - grabY,
        pixelsPerMinute: _pixelsPerMinute,
      );
      final int snapped = widget.layoutService.snapMinute(rawMin);
      return widget.layoutService.computeMoveSchedule(
        targetStartMinute: snapped,
        originalDurationMinutes: task.endMinute! - task.startMinute!,
      );
    }
    final double rawMin = widget.layoutService.minuteFromOffsetY(
      _trackLocalDy(globalOffset),
      pixelsPerMinute: _pixelsPerMinute,
    );
    final int snapped = widget.layoutService.snapFloorMinute(rawMin);
    return widget.layoutService.computeDropSchedule(
      snappedStartMinute: snapped,
    );
  }

  void _startTaskDrag() {
    _dragCancelController.beginDrag(
      onCancelled: () {
        if (mounted) {
          setState(() => _dropPreview = null);
        }
      },
    );
  }

  void _ensureDragCancelWatch() {
    if (!_dragCancelController.isActive && !_dragCancelController.isCancelled) {
      _startTaskDrag();
    }
  }

  void _cancelBlankDrag() {
    if (_dragCreatePreview != null) {
      setState(() => _dragCreatePreview = null);
    }
  }

  void _previewResize(String taskId, TimelineSlotRange? preview) {
    setState(() {
      _resizingTaskId = preview == null ? null : taskId;
      _resizePreviewRange = preview;
    });
  }

  void _handleBlankTap(double localY) {
    final double rawMin = widget.layoutService.minuteFromOffsetY(
      localY - DayTimelinePane.verticalPadding,
      pixelsPerMinute: _pixelsPerMinute,
    );
    final int snappedStart = widget.layoutService.snapFloorMinute(rawMin);
    final TimelineSlotRange range = widget.layoutService.computeDropSchedule(
      snappedStartMinute: snappedStart,
    );
    widget.onCreateScheduledSlot(range.startMinute, range.endMinute);
  }

  TimelineSlotRange _computeBlankDragRange(double anchorY, double currentY) {
    final double rawAnchor = widget.layoutService.minuteFromOffsetY(
      anchorY - DayTimelinePane.verticalPadding,
      pixelsPerMinute: _pixelsPerMinute,
    );
    final double rawCurrent = widget.layoutService.minuteFromOffsetY(
      currentY - DayTimelinePane.verticalPadding,
      pixelsPerMinute: _pixelsPerMinute,
    );
    final int anchor = rawCurrent >= rawAnchor
        ? widget.layoutService.snapFloorMinute(rawAnchor)
        : widget.layoutService.snapMinute(rawAnchor);
    final int current = widget.layoutService.snapMinute(rawCurrent);
    return widget.layoutService.computeDragCreateRange(
      anchorMinute: anchor,
      currentMinute: current,
    );
  }

  void _handleBlankDragUpdate(double anchorY, double currentY) {
    final TimelineSlotRange next = _computeBlankDragRange(anchorY, currentY);
    if (_dragCreatePreview != next) {
      setState(() => _dragCreatePreview = next);
    }
  }

  void _handleBlankDragEnd(double anchorY, double endY) {
    final TimelineSlotRange created = _computeBlankDragRange(anchorY, endY);
    setState(() => _dragCreatePreview = null);
    widget.onCreateScheduledSlot(created.startMinute, created.endMinute);
  }

  void _handleDropMove(DragTargetDetails<TaskDragData> details) {
    _ensureDragCancelWatch();
    if (_dragCancelController.isCancelled) {
      return;
    }
    final TimelineSlotRange next = _computeDropRange(
      details.data,
      details.offset,
    );
    if (_dropPreview != next) {
      setState(() => _dropPreview = next);
    }
  }

  void _handleDropAccept(DragTargetDetails<TaskDragData> details) {
    final bool wasCancelled = _dragCancelController.consumeCancelled();
    setState(() => _dropPreview = null);
    if (wasCancelled) {
      return;
    }
    final TimelineSlotRange range = _computeDropRange(
      details.data,
      details.offset,
    );
    final TaskItem task = details.data.task;
    if (task.isScheduled &&
        task.startMinute == range.startMinute &&
        task.endMinute == range.endMinute) {
      return;
    }
    widget.onScheduleTask(task, range.startMinute, range.endMinute);
  }
}
