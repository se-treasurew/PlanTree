import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/services/timeline_layout_service.dart';
import '../views/day/timeline_grid_painter.dart';
import '../views/day/timeline_overlays.dart';
import 'desktop_note_timeline_block.dart';

const double kNoteTimelinePpm = 0.8;
const double kNoteTimelineLabelWidth = 42.0;
const double kNoteTimelineVPadding = 10.0;
const double kNoteTimelineRPadding = 8.0;

/// Stateless `00:00–24:00` track stack rendering grid lines, blank-slot canvas,
/// preview overlay, positioned blocks, and today's current-time indicator.
class DesktopNoteTimelineStack extends StatelessWidget {
  const DesktopNoteTimelineStack({
    super.key,
    required this.trackKey,
    required this.totalHeight,
    required this.width,
    required this.trackWidth,
    required this.layoutService,
    required this.blocks,
    required this.previewRange,
    required this.resizingTaskId,
    required this.resizePreviewRange,
    required this.isViewingToday,
    required this.localNow,
    required this.onDragPreviewChanged,
    required this.onSlotSelected,
    required this.onToggleDone,
    required this.onUnscheduleTask,
    required this.onOpenInMainPanel,
    required this.onDeferNext,
    required this.onCancelTask,
    required this.onDeleteTask,
    required this.onResizePreview,
    required this.onScheduleTask,
  });

  final GlobalKey trackKey;
  final double totalHeight;
  final double width;
  final double trackWidth;
  final TimelineLayoutService layoutService;
  final List<TimelinePositionedItem<DesktopNoteTaskEntry>> blocks;
  final TimelineSlotRange? previewRange;
  final String? resizingTaskId;
  final TimelineSlotRange? resizePreviewRange;
  final bool isViewingToday;
  final DateTime localNow;
  final ValueChanged<TimelineSlotRange?> onDragPreviewChanged;
  final ValueChanged<TimelineSlotRange> onSlotSelected;
  final void Function(DesktopNoteTaskEntry task) onToggleDone;
  final ValueChanged<String> onUnscheduleTask;
  final VoidCallback onOpenInMainPanel;
  final ValueChanged<String> onDeferNext;
  final ValueChanged<String> onCancelTask;
  final ValueChanged<String> onDeleteTask;
  final void Function(String taskId, TimelineSlotRange? preview) onResizePreview;
  final void Function(String taskId, int start, int end) onScheduleTask;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return SizedBox(
      key: trackKey,
      height: totalHeight,
      width: width,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: TimelineGridPainter(
                tokens: tokens,
                labelStyle: textTheme.labelSmall!,
                pixelsPerMinute: kNoteTimelinePpm,
                labelWidth: kNoteTimelineLabelWidth,
                verticalPadding: kNoteTimelineVPadding,
              ),
            ),
          ),
          Positioned(
            left: kNoteTimelineLabelWidth,
            right: kNoteTimelineRPadding,
            top: 0,
            bottom: 0,
            child: DesktopNoteTimelineCanvas(
              layoutService: layoutService,
              onDragPreviewChanged: onDragPreviewChanged,
              onSlotSelected: onSlotSelected,
            ),
          ),
          if (previewRange != null)
            TimelineRangePreviewOverlay(
              range: previewRange!,
              trackWidth: trackWidth,
              labelWidth: kNoteTimelineLabelWidth,
              verticalPadding: kNoteTimelineVPadding,
              pixelsPerMinute: kNoteTimelinePpm,
              layoutService: layoutService,
            ),
          for (final TimelinePositionedItem<DesktopNoteTaskEntry> b in blocks)
            _buildBlock(b),
          if (isViewingToday)
            TimelineCurrentTimeLine(
              localNow: localNow,
              labelWidth: kNoteTimelineLabelWidth,
              rightPadding: kNoteTimelineRPadding,
              verticalPadding: kNoteTimelineVPadding,
              pixelsPerMinute: kNoteTimelinePpm,
              layoutService: layoutService,
            ),
        ],
      ),
    );
  }

  Widget _buildBlock(TimelinePositionedItem<DesktopNoteTaskEntry> block) {
    final DesktopNoteTaskEntry task = block.item;
    final TimelineSlotRange range =
        (resizingTaskId == task.id && resizePreviewRange != null)
            ? resizePreviewRange!
            : TimelineSlotRange(
                startMinute: block.startMinute,
                endMinute: block.endMinute,
              );
    const double gap = 3.0;
    final double colW =
        (trackWidth - (gap * (block.columnCount - 1))) / block.columnCount;
    return Positioned(
      key: ValueKey<String>('note_timeline_block_${task.id}'),
      left: kNoteTimelineLabelWidth + (block.columnIndex * (colW + gap)),
      top: kNoteTimelineVPadding +
          layoutService.offsetYFromMinute(
            range.startMinute,
            pixelsPerMinute: kNoteTimelinePpm,
          ),
      width: colW,
      height: (range.durationMinutes * kNoteTimelinePpm).clamp(16.0, 1440.0),
      child: DesktopNoteTimelineBlock(
        task: task,
        displayRange: range,
        pixelsPerMinute: kNoteTimelinePpm,
        layoutService: layoutService,
        onToggleDone: () => onToggleDone(task),
        onUnschedule: () => onUnscheduleTask(task.id),
        onOpenInMainPanel: onOpenInMainPanel,
        onDeferNext: () => onDeferNext(task.id),
        onCancel: () => onCancelTask(task.id),
        onDelete: () => onDeleteTask(task.id),
        onResizePreview: (TimelineSlotRange? p) => onResizePreview(task.id, p),
        onResizeCommit: (TimelineSlotRange r) =>
            onScheduleTask(task.id, r.startMinute, r.endMinute),
      ),
    );
  }
}

/// Transparent blank-slot hit target handling single tap (30m) and vertical
/// drag-select creation on the Desktop Note `00:00–24:00` timeline.
class DesktopNoteTimelineCanvas extends StatefulWidget {
  const DesktopNoteTimelineCanvas({
    super.key,
    required this.layoutService,
    required this.onDragPreviewChanged,
    required this.onSlotSelected,
  });

  final TimelineLayoutService layoutService;
  final ValueChanged<TimelineSlotRange?> onDragPreviewChanged;
  final ValueChanged<TimelineSlotRange> onSlotSelected;

  @override
  State<DesktopNoteTimelineCanvas> createState() =>
      _DesktopNoteTimelineCanvasState();
}

class _DesktopNoteTimelineCanvasState extends State<DesktopNoteTimelineCanvas> {
  int? _anchorMinute;
  TimelineSlotRange? _preview;

  double _rawMin(double localDy) => widget.layoutService.minuteFromOffsetY(
        localDy - kNoteTimelineVPadding,
        pixelsPerMinute: kNoteTimelinePpm,
      );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: const ValueKey<String>('note_timeline_blank_canvas'),
      behavior: HitTestBehavior.translucent,
      onTapUp: (TapUpDetails d) {
        final int snapped =
            widget.layoutService.snapFloorMinute(_rawMin(d.localPosition.dy));
        widget.onSlotSelected(
          widget.layoutService.computeDropSchedule(snappedStartMinute: snapped),
        );
      },
      onVerticalDragStart: (DragStartDetails d) {
        final int anchor =
            widget.layoutService.snapFloorMinute(_rawMin(d.localPosition.dy));
        _anchorMinute = anchor;
        _preview = widget.layoutService.computeDragCreateRange(
          anchorMinute: anchor,
          currentMinute: anchor + TimelineLayoutService.minDurationMinutes,
        );
        widget.onDragPreviewChanged(_preview);
      },
      onVerticalDragUpdate: (DragUpdateDetails d) {
        final int? anchor = _anchorMinute;
        if (anchor == null) return;
        _preview = widget.layoutService.computeDragCreateRange(
          anchorMinute: anchor,
          currentMinute:
              widget.layoutService.snapMinute(_rawMin(d.localPosition.dy)),
        );
        widget.onDragPreviewChanged(_preview);
      },
      onVerticalDragEnd: (_) {
        final TimelineSlotRange? created = _preview;
        _anchorMinute = null;
        _preview = null;
        widget.onDragPreviewChanged(null);
        if (created != null) widget.onSlotSelected(created);
      },
      onVerticalDragCancel: () {
        _anchorMinute = null;
        _preview = null;
        widget.onDragPreviewChanged(null);
      },
    );
  }
}
