import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/services/timeline_layout_service.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_timeline_canvas.dart';
import 'desktop_note_timeline_parts.dart';

/// Compact `00:00–24:00` day timeline tailored for the Desktop Note window.
class DesktopNoteTimeline extends StatefulWidget {
  const DesktopNoteTimeline({
    super.key,
    required this.selectedDateKey,
    required this.isViewingToday,
    required this.scheduledTasks,
    required this.onScheduleTask,
    required this.onCreateScheduledTask,
    required this.onUnscheduleTask,
    required this.onToggleDone,
    required this.onOpenInMainPanel,
    required this.onDeferNext,
    required this.onCancelTask,
    required this.onDeleteTask,
    this.localClock,
  });

  final String selectedDateKey;
  final bool isViewingToday;
  final List<DesktopNoteTaskEntry> scheduledTasks;
  final void Function(String taskId, int startMinute, int endMinute) onScheduleTask;
  final void Function(String title, int startMinute, int endMinute) onCreateScheduledTask;
  final ValueChanged<String> onUnscheduleTask;
  final void Function(DesktopNoteTaskEntry task) onToggleDone;
  final VoidCallback onOpenInMainPanel;
  final ValueChanged<String> onDeferNext;
  final ValueChanged<String> onCancelTask;
  final ValueChanged<String> onDeleteTask;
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

  Timer? _clockTimer;
  late DateTime _localNow;
  TimelineSlotRange? _hoverRange;
  TimelineSlotRange? _dropPreview;
  TimelineSlotRange? _dragCreatePreview;
  TimelineSlotRange? _pendingCreateRange;
  String? _resizingTaskId;
  TimelineSlotRange? _resizePreviewRange;

  DateTime _now() => (widget.localClock ?? DateTime.now)();

  double _preferredScrollOffset() {
    int targetMin = TimelineLayoutService.defaultScrollMinute;
    if (widget.isViewingToday) {
      targetMin = ((_localNow.hour * 60) + _localNow.minute - 120).clamp(0, 1140);
    } else if (widget.scheduledTasks.isNotEmpty) {
      targetMin = (widget.scheduledTasks.first.startMinute! - 60).clamp(0, 1140);
    }
    return targetMin * kNoteTimelinePpm;
  }

  @override
  void initState() {
    super.initState();
    _localNow = _now();
    _scrollController = ScrollController(initialScrollOffset: _preferredScrollOffset());
    _clockTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _localNow = _now());
    });
  }

  @override
  void didUpdateWidget(covariant DesktopNoteTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedDateKey != widget.selectedDateKey) {
      _pendingCreateRange = null;
      _createController.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          final double max = _scrollController.position.maxScrollExtent;
          _scrollController.jumpTo(_preferredScrollOffset().clamp(0.0, max));
        }
      });
    }
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _scrollController.dispose();
    _createController.dispose();
    _createFocus.dispose();
    super.dispose();
  }

  TimelineSlotRange _dropRange(DesktopNoteTaskEntry task, Offset globalOffset) {
    final RenderBox? box = _trackKey.currentContext?.findRenderObject() as RenderBox?;
    final double dy = box == null ? 0 : box.globalToLocal(globalOffset).dy;
    final double rawMin = _layout.minuteFromOffsetY(
      dy - kNoteTimelineVPadding,
      pixelsPerMinute: kNoteTimelinePpm,
    );
    final int snapped = _layout.snapFloorMinute(rawMin);
    if (task.isScheduled) {
      return _layout.computeMoveSchedule(
        targetStartMinute: snapped,
        originalDurationMinutes: task.endMinute! - task.startMinute!,
      );
    }
    return _layout.computeDropSchedule(snappedStartMinute: snapped);
  }

  void _openCreate(TimelineSlotRange range) {
    setState(() => _pendingCreateRange = range);
    _createController.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _createFocus.requestFocus();
    });
  }

  void _commitCreate() {
    final TimelineSlotRange? range = _pendingCreateRange;
    final String title = _createController.text.trim();
    setState(() => _pendingCreateRange = null);
    _createController.clear();
    if (range != null && title.isNotEmpty) {
      widget.onCreateScheduledTask(title, range.startMinute, range.endMinute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<TimelinePositionedItem<DesktopNoteTaskEntry>> blocks =
        _layout.layoutNoteBlocks(widget.scheduledTasks);
    const double totalHeight =
        (1440 * kNoteTimelinePpm) + (kNoteTimelineVPadding * 2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_pendingCreateRange != null)
          DesktopNoteTimelineCreateBar(
            range: _pendingCreateRange!,
            controller: _createController,
            focusNode: _createFocus,
            onCommit: _commitCreate,
            onCancel: () {
              setState(() => _pendingCreateRange = null);
              _createController.clear();
            },
          ),
        Expanded(
          child: SingleChildScrollView(
            key: const ValueKey<String>('note_timeline_scroll'),
            controller: _scrollController,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final double trackW = (c.maxWidth -
                        kNoteTimelineLabelWidth -
                        kNoteTimelineRPadding)
                    .clamp(80.0, double.infinity);
                final TimelineSlotRange? preview =
                    _dragCreatePreview ?? _dropPreview ?? _pendingCreateRange;
                return DragTarget<DesktopNoteDragData>(
                  key: const ValueKey<String>('note_timeline_drop_target'),
                  onWillAcceptWithDetails: (_) => true,
                  onMove: (DragTargetDetails<DesktopNoteDragData> d) {
                    final TimelineSlotRange next = _dropRange(d.data.task, d.offset);
                    if (_dropPreview != next) setState(() => _dropPreview = next);
                  },
                  onLeave: (_) => setState(() => _dropPreview = null),
                  onAcceptWithDetails: (DragTargetDetails<DesktopNoteDragData> d) {
                    final TimelineSlotRange r = _dropRange(d.data.task, d.offset);
                    setState(() => _dropPreview = null);
                    widget.onScheduleTask(d.data.task.id, r.startMinute, r.endMinute);
                  },
                  builder: (_, _, _) => DesktopNoteTimelineStack(
                    trackKey: _trackKey,
                    totalHeight: totalHeight,
                    width: c.maxWidth,
                    trackWidth: trackW,
                    layoutService: _layout,
                    blocks: blocks,
                    previewRange: preview,
                    hoverRange: _hoverRange,
                    resizingTaskId: _resizingTaskId,
                    resizePreviewRange: _resizePreviewRange,
                    isViewingToday: widget.isViewingToday,
                    localNow: _localNow,
                    onHoverRangeChanged: (TimelineSlotRange? r) =>
                        setState(() => _hoverRange = r),
                    onDragPreviewChanged: (TimelineSlotRange? r) =>
                        setState(() => _dragCreatePreview = r),
                    onSlotSelected: _openCreate,
                    onToggleDone: widget.onToggleDone,
                    onUnscheduleTask: widget.onUnscheduleTask,
                    onOpenInMainPanel: widget.onOpenInMainPanel,
                    onDeferNext: widget.onDeferNext,
                    onCancelTask: widget.onCancelTask,
                    onDeleteTask: widget.onDeleteTask,
                    onResizePreview: (String id, TimelineSlotRange? p) => setState(() {
                      _resizingTaskId = p == null ? null : id;
                      _resizePreviewRange = p;
                    }),
                    onScheduleTask: widget.onScheduleTask,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
