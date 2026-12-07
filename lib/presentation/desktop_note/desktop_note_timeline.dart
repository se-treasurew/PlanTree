import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/services/timeline_layout_service.dart';
import '../widgets/threshold_draggable.dart';
import '../widgets/timeline_zoom_controls.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_timeline_canvas.dart';
import 'desktop_note_timeline_parts.dart';

/// Compact `00:00–24:00` day timeline tailored for the Desktop Note window.
class DesktopNoteTimeline extends StatefulWidget {
  const DesktopNoteTimeline({
    super.key,
    required this.selectedDateKey, required this.isViewingToday, required this.scheduledTasks,
    required this.onScheduleTask, required this.onCreateScheduledTask, required this.onUnscheduleTask,
    required this.onToggleDone, required this.onOpenInMainPanel, required this.onDeferNext,
    required this.onCancelTask, required this.onDeleteTask,
    this.zoomPanEnabled = true, this.dragLockThresholdPercent = TimelineLayoutService.defaultDragLockThresholdPercent, this.localClock,
  });

  final String selectedDateKey;
  final bool isViewingToday, zoomPanEnabled;
  final int dragLockThresholdPercent;
  final List<DesktopNoteTaskEntry> scheduledTasks;
  final void Function(String taskId, int startMinute, int endMinute) onScheduleTask;
  final Future<bool> Function(String title, int startMinute, int endMinute) onCreateScheduledTask;
  final ValueChanged<String> onUnscheduleTask, onDeferNext, onCancelTask, onDeleteTask;
  final void Function(DesktopNoteTaskEntry task) onToggleDone;
  final VoidCallback onOpenInMainPanel;
  final DateTime Function()? localClock;

  @override
  State<DesktopNoteTimeline> createState() => _DesktopNoteTimelineState();
}

class _DesktopNoteTimelineState extends State<DesktopNoteTimeline> {
  static const TimelineLayoutService _layout = TimelineLayoutService();

  late final ScrollController _scrollController;
  final GlobalKey _trackKey = GlobalKey();
  final TextEditingController _createController = TextEditingController();
  final FocusNode _createFocus = FocusNode();
  final TimelineRightDragGuard _rightDragGuard = TimelineRightDragGuard();
  final TimelineDragCancelController _dragCancel = TimelineDragCancelController();

  Timer? _clockTimer;
  late DateTime _localNow;
  double _pixelsPerMinute = kNoteTimelineDefaultPpm;
  double _lastViewportHeight = 320.0;
  TimelineSlotRange? _hoverRange, _dropPreview, _dragCreatePreview, _pendingCreateRange, _resizePreviewRange;
  String? _resizingTaskId;

  DateTime _now() => (widget.localClock ?? DateTime.now)();

  double _preferredScrollOffset({double? ppm}) {
    int targetMin = TimelineLayoutService.defaultScrollMinute;
    if (widget.isViewingToday) {
      targetMin = ((_localNow.hour * 60) + _localNow.minute - 120).clamp(0, 1140);
    } else if (widget.scheduledTasks.isNotEmpty) {
      targetMin = (widget.scheduledTasks.first.startMinute! - 60).clamp(0, 1140);
    }
    return targetMin * (ppm ?? _pixelsPerMinute);
  }

  void _jumpToOffset(double offset) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.jumpTo(offset.clamp(0.0, _scrollController.position.maxScrollExtent));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _localNow = _now();
    _scrollController = ScrollController(initialScrollOffset: _preferredScrollOffset());
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) { if (mounted) setState(() => _localNow = _now()); });
  }

  @override
  void didUpdateWidget(covariant DesktopNoteTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.zoomPanEnabled && !widget.zoomPanEnabled) _pixelsPerMinute = kNoteTimelineDefaultPpm;
    if (oldWidget.selectedDateKey != widget.selectedDateKey) {
      _pendingCreateRange = null; _hoverRange = null; _dragCreatePreview = null;
      _dropPreview = null; _resizingTaskId = null; _resizePreviewRange = null;
      _createController.clear();
      _jumpToOffset(_preferredScrollOffset());
    }
  }

  @override
  void dispose() {
    _dragCancel.dispose(); _clockTimer?.cancel(); _scrollController.dispose();
    _createController.dispose(); _createFocus.dispose(); super.dispose();
  }

  void _applyZoom(double factor, double cursorViewportY) {
    final TimelineZoomResult next = _layout.computeCursorAnchoredZoom(
      currentPpm: _pixelsPerMinute, zoomFactor: factor, minPpm: kNoteTimelineMinPpm, maxPpm: kNoteTimelineMaxPpm,
      currentScrollOffset: _scrollController.hasClients ? _scrollController.offset : 0.0,
      cursorViewportY: cursorViewportY, verticalPadding: kNoteTimelineVPadding, viewportHeight: _lastViewportHeight,
    );
    setState(() { _pixelsPerMinute = next.pixelsPerMinute; _hoverRange = null; });
    _jumpToOffset(next.scrollOffset);
  }

  void _panByDeltaY(double dy) {
    if (!_scrollController.hasClients) return;
    _scrollController.jumpTo((_scrollController.offset - dy).clamp(0.0, _scrollController.position.maxScrollExtent));
  }

  void _resetZoomAndPosition() {
    setState(() { _pixelsPerMinute = kNoteTimelineDefaultPpm; _hoverRange = null; });
    _jumpToOffset(_preferredScrollOffset(ppm: kNoteTimelineDefaultPpm));
  }

  TimelineSlotRange _dropRange(DesktopNoteDragData data, Offset globalOffset) {
    final RenderBox? box = _trackKey.currentContext?.findRenderObject() as RenderBox?;
    final double dy = box == null ? 0 : box.globalToLocal(globalOffset).dy;
    final DesktopNoteTaskEntry task = data.task;
    if (data.fromTimeline && task.isScheduled) {
      final int snapped = _layout.snapMinute(_layout.minuteFromOffsetY(dy - kNoteTimelineVPadding - (data.grabOffset?.localY ?? 0.0), pixelsPerMinute: _pixelsPerMinute));
      return _layout.computeMoveSchedule(targetStartMinute: snapped, originalDurationMinutes: task.endMinute! - task.startMinute!);
    }
    return _layout.computeDropSchedule(snappedStartMinute: _layout.snapFloorMinute(_layout.minuteFromOffsetY(dy - kNoteTimelineVPadding, pixelsPerMinute: _pixelsPerMinute)));
  }

  void _watchDragCancel() {
    if (!_dragCancel.isActive && !_dragCancel.isCancelled) {
      _dragCancel.beginDrag(onCancelled: () { if (mounted) setState(() => _dropPreview = null); });
    }
  }

  void _openCreate(TimelineSlotRange range) {
    setState(() { _pendingCreateRange = range; _hoverRange = null; });
    _createController.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _createFocus.requestFocus(); });
  }

  Future<void> _commitCreate() async {
    final TimelineSlotRange? range = _pendingCreateRange;
    final String title = _createController.text.trim();
    if (range == null || title.isEmpty) return;
    final bool saved = await widget.onCreateScheduledTask(title, range.startMinute, range.endMinute);
    if (mounted && saved && identical(range, _pendingCreateRange) && title == _createController.text.trim()) {
      setState(() => _pendingCreateRange = _hoverRange = null);
      _createController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<TimelinePositionedItem<DesktopNoteTaskEntry>> blocks = _layout.layoutNoteBlocks(widget.scheduledTasks);
    final double totalHeight = (1440 * _pixelsPerMinute) + (kNoteTimelineVPadding * 2);
    final int scalePercent = (_pixelsPerMinute / kNoteTimelineDefaultPpm * 100).round();
    final bool isDragLocked = _layout.isOverviewZoom(_pixelsPerMinute, defaultPpm: kNoteTimelineDefaultPpm, lockThresholdPercent: widget.dragLockThresholdPercent);
    final bool isDense = _pixelsPerMinute < (kNoteTimelineDefaultPpm * TimelineLayoutService.overviewZoomRatioThreshold);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_pendingCreateRange != null)
          DesktopNoteTimelineCreateBar(
            key: const ValueKey<String>('note_timeline_create_bar'),
            range: _pendingCreateRange!, controller: _createController, focusNode: _createFocus,
            onCommit: () => unawaited(_commitCreate()),
            onCancel: () { setState(() { _pendingCreateRange = null; _hoverRange = null; }); _createController.clear(); },
          ),
        Expanded(
          key: const ValueKey<String>('note_timeline_viewport'),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              _lastViewportHeight = c.maxHeight;
              final double trackW = (c.maxWidth - kNoteTimelineLabelWidth - kNoteTimelineRPadding).clamp(80.0, double.infinity);
              final TimelineSlotRange? preview = _dragCreatePreview ?? _dropPreview ?? _pendingCreateRange;
              return Stack(
                children: <Widget>[
                  Positioned.fill(
                    key: const ValueKey<String>('note_timeline_surface_fill'),
                    child: TimelineZoomPanSurface(
                      enabled: widget.zoomPanEnabled, rightDragGuard: _rightDragGuard,
                      onWheelZoom: _applyZoom, onPanDeltaY: _panByDeltaY,
                      child: SingleChildScrollView(
                        key: const ValueKey<String>('note_timeline_scroll'),
                        controller: _scrollController,
                        physics: widget.zoomPanEnabled ? const NeverScrollableScrollPhysics() : null,
                        child: DragTarget<DesktopNoteDragData>(
                          key: const ValueKey<String>('note_timeline_drop_target'),
                          onWillAcceptWithDetails: (_) => true,
                          onMove: (DragTargetDetails<DesktopNoteDragData> d) {
                            _watchDragCancel();
                            if (_dragCancel.isCancelled) return;
                            final TimelineSlotRange next = _dropRange(d.data, d.offset);
                            if (_dropPreview != next) setState(() => _dropPreview = next);
                          },
                          onLeave: (_) => setState(() => _dropPreview = null),
                          onAcceptWithDetails: (DragTargetDetails<DesktopNoteDragData> d) {
                            final bool aborted = _dragCancel.consumeCancelled();
                            setState(() => _dropPreview = null);
                            if (aborted) return;
                            final TimelineSlotRange r = _dropRange(d.data, d.offset);
                            final DesktopNoteTaskEntry t = d.data.task;
                            if (t.isScheduled && t.startMinute == r.startMinute && t.endMinute == r.endMinute) return;
                            widget.onScheduleTask(t.id, r.startMinute, r.endMinute);
                          },
                          builder: (_, _, _) => DesktopNoteTimelineStack(
                            trackKey: _trackKey, totalHeight: totalHeight, width: c.maxWidth, trackWidth: trackW,
                            pixelsPerMinute: _pixelsPerMinute, layoutService: _layout, blocks: blocks,
                            previewRange: preview, hoverRange: _hoverRange, resizingTaskId: _resizingTaskId,
                            resizePreviewRange: _resizePreviewRange, isViewingToday: widget.isViewingToday,
                            localNow: _localNow, isDragLocked: isDragLocked, isDenseHeight: isDense, dragCancelController: _dragCancel,
                            onDragStarted: _watchDragCancel, onDragEnded: _dragCancel.endDrag,
                            shouldSuppressContextMenu: _rightDragGuard.consumeSuppressed,
                            onHoverRangeChanged: (TimelineSlotRange? r) { if (_hoverRange != r) setState(() => _hoverRange = r); },
                            onDragPreviewChanged: (TimelineSlotRange? r) { if (_dragCreatePreview != r) setState(() => _dragCreatePreview = r); },
                            onSlotSelected: _openCreate, onToggleDone: widget.onToggleDone,
                            onUnscheduleTask: widget.onUnscheduleTask, onOpenInMainPanel: widget.onOpenInMainPanel,
                            onDeferNext: widget.onDeferNext, onCancelTask: widget.onCancelTask, onDeleteTask: widget.onDeleteTask,
                            onResizePreview: (String id, TimelineSlotRange? p) => setState(() { _resizingTaskId = p == null ? null : id; _resizePreviewRange = p; }),
                            onScheduleTask: widget.onScheduleTask,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.zoomPanEnabled)
                    Positioned(
                      key: const ValueKey<String>('note_timeline_zoom_controls_slot'),
                      right: 8, bottom: 8,
                      child: TimelineZoomControlsBar(
                        keyPrefix: 'note_timeline', scalePercent: scalePercent, compact: true,
                        onZoomOut: () => _applyZoom(1.0 / TimelineZoomPanSurface.wheelZoomStep, _lastViewportHeight / 2),
                        onReset: _resetZoomAndPosition,
                        onZoomIn: () => _applyZoom(TimelineZoomPanSurface.wheelZoomStep, _lastViewportHeight / 2),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
