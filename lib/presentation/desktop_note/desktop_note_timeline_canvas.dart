import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/services/timeline_layout_service.dart';
import '../views/day/timeline_overlays.dart';
import '../widgets/threshold_draggable.dart';
import '../widgets/timeline_slot_selection_surface.dart';
import 'desktop_note_timeline_block.dart';
import 'desktop_note_timeline_grid.dart';

const double kNoteTimelineDefaultPpm = 0.8;
const double kNoteTimelineMinPpm = 0.16;
const double kNoteTimelineMaxPpm = 2.0;
const double kNoteTimelineLabelWidth = 46.0;
const double kNoteTimelineVPadding = 12.0;
const double kNoteTimelineRPadding = 10.0;

class DesktopNoteTimelineStack extends StatelessWidget {
  const DesktopNoteTimelineStack({
    super.key,
    required this.trackKey, required this.totalHeight, required this.width, required this.trackWidth,
    required this.pixelsPerMinute, required this.layoutService, required this.blocks,
    required this.previewRange, required this.hoverRange, required this.resizingTaskId,
    required this.resizePreviewRange, required this.isViewingToday, required this.localNow,
    required this.onHoverRangeChanged, required this.onDragPreviewChanged, required this.onSlotSelected,
    required this.onToggleDone, required this.onUnscheduleTask, required this.onOpenInMainPanel,
    required this.onDeferNext, required this.onCancelTask, required this.onDeleteTask,
    required this.onResizePreview, required this.onScheduleTask,
    this.isDragLocked = false, this.isDenseHeight = false, this.dragCancelController,
    this.onDragStarted, this.onDragEnded, this.shouldSuppressContextMenu,
  });

  final GlobalKey trackKey;
  final double totalHeight, width, trackWidth, pixelsPerMinute;
  final TimelineLayoutService layoutService;
  final List<TimelinePositionedItem<DesktopNoteTaskEntry>> blocks;
  final TimelineSlotRange? previewRange, hoverRange, resizePreviewRange;
  final String? resizingTaskId;
  final bool isViewingToday, isDragLocked, isDenseHeight;
  final DateTime localNow;
  final ValueChanged<TimelineSlotRange?> onHoverRangeChanged, onDragPreviewChanged;
  final ValueChanged<TimelineSlotRange> onSlotSelected;
  final void Function(DesktopNoteTaskEntry task) onToggleDone;
  final ValueChanged<String> onUnscheduleTask, onDeferNext, onCancelTask, onDeleteTask;
  final VoidCallback onOpenInMainPanel;
  final void Function(String taskId, TimelineSlotRange? preview) onResizePreview;
  final void Function(String taskId, int start, int end) onScheduleTask;
  final TimelineDragCancelController? dragCancelController;
  final VoidCallback? onDragStarted, onDragEnded;
  final bool Function()? shouldSuppressContextMenu;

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
            key: const ValueKey<String>('note_timeline_grid'),
            child: CustomPaint(
              painter: DesktopNoteTimelineGridPainter(
                tokens: tokens,
                labelStyle: textTheme.labelSmall!,
                pixelsPerMinute: pixelsPerMinute,
                labelWidth: kNoteTimelineLabelWidth,
                rightPadding: kNoteTimelineRPadding,
                verticalPadding: kNoteTimelineVPadding,
              ),
            ),
          ),
          Positioned(
            key: const ValueKey<String>('note_timeline_canvas_slot'),
            left: kNoteTimelineLabelWidth, right: kNoteTimelineRPadding, top: 0, bottom: 0,
            child: DesktopNoteTimelineCanvas(
              pixelsPerMinute: pixelsPerMinute,
              layoutService: layoutService,
              onHoverRangeChanged: onHoverRangeChanged,
              onDragPreviewChanged: onDragPreviewChanged,
              onSlotSelected: onSlotSelected,
            ),
          ),
          if (hoverRange != null && previewRange == null)
            DesktopNoteHoverSlotOverlay(
              key: const ValueKey<String>('note_timeline_hover_overlay'),
              range: hoverRange!,
              trackWidth: trackWidth,
              labelWidth: kNoteTimelineLabelWidth,
              verticalPadding: kNoteTimelineVPadding,
              pixelsPerMinute: pixelsPerMinute,
              layoutService: layoutService,
            ),
          if (previewRange != null)
            TimelineRangePreviewOverlay(
              key: const ValueKey<String>('note_timeline_preview_overlay'),
              range: previewRange!,
              trackWidth: trackWidth,
              labelWidth: kNoteTimelineLabelWidth,
              verticalPadding: kNoteTimelineVPadding,
              pixelsPerMinute: pixelsPerMinute,
              layoutService: layoutService,
            ),
          for (final TimelinePositionedItem<DesktopNoteTaskEntry> b in blocks) _buildBlock(b),
          if (isViewingToday)
            DesktopNoteCurrentTimeLine(
              key: const ValueKey<String>('note_timeline_now_line'),
              localNow: localNow,
              labelWidth: kNoteTimelineLabelWidth,
              rightPadding: kNoteTimelineRPadding,
              verticalPadding: kNoteTimelineVPadding,
              pixelsPerMinute: pixelsPerMinute,
              layoutService: layoutService,
            ),
        ],
      ),
    );
  }

  Widget _buildBlock(TimelinePositionedItem<DesktopNoteTaskEntry> block) {
    final DesktopNoteTaskEntry task = block.item;
    final TimelineSlotRange range = (resizingTaskId == task.id && resizePreviewRange != null)
        ? resizePreviewRange!
        : TimelineSlotRange(startMinute: block.startMinute, endMinute: block.endMinute);
    const double gap = 3.0;
    final double colW = (trackWidth - (gap * (block.columnCount - 1))) / block.columnCount;
    final double minH = isDenseHeight ? 5.0 : 16.0;
    final double blockH = (range.durationMinutes * pixelsPerMinute).clamp(minH, 1440.0 * pixelsPerMinute);
    return Positioned(
      key: ValueKey<String>('note_timeline_block_${task.id}'),
      left: kNoteTimelineLabelWidth + (block.columnIndex * (colW + gap)),
      top: kNoteTimelineVPadding + layoutService.offsetYFromMinute(range.startMinute, pixelsPerMinute: pixelsPerMinute),
      width: colW,
      height: blockH,
      child: DesktopNoteTimelineBlock(
        task: task, displayRange: range, blockHeight: blockH, pixelsPerMinute: pixelsPerMinute,
        layoutService: layoutService, allowDirectDrag: !isDragLocked, allowEdgeResize: !isDragLocked,
        dragCancelController: dragCancelController, onDragStarted: onDragStarted, onDragEnded: onDragEnded,
        shouldSuppressContextMenu: shouldSuppressContextMenu,
        onToggleDone: () => onToggleDone(task), onUnschedule: () => onUnscheduleTask(task.id),
        onOpenInMainPanel: onOpenInMainPanel, onDeferNext: () => onDeferNext(task.id),
        onCancel: () => onCancelTask(task.id), onDelete: () => onDeleteTask(task.id),
        onResizePreview: (TimelineSlotRange? p) => onResizePreview(task.id, p),
        onResizeCommit: (TimelineSlotRange r) => onScheduleTask(task.id, r.startMinute, r.endMinute),
      ),
    );
  }
}

class DesktopNoteTimelineCanvas extends StatefulWidget {
  const DesktopNoteTimelineCanvas({
    super.key,
    required this.pixelsPerMinute,
    required this.layoutService,
    required this.onHoverRangeChanged,
    required this.onDragPreviewChanged,
    required this.onSlotSelected,
  });

  final double pixelsPerMinute;
  final TimelineLayoutService layoutService;
  final ValueChanged<TimelineSlotRange?> onHoverRangeChanged;
  final ValueChanged<TimelineSlotRange?> onDragPreviewChanged;
  final ValueChanged<TimelineSlotRange> onSlotSelected;

  @override
  State<DesktopNoteTimelineCanvas> createState() => _DesktopNoteTimelineCanvasState();
}

class _DesktopNoteTimelineCanvasState extends State<DesktopNoteTimelineCanvas> {
  bool _isDragging = false;

  double _rawMin(double localDy) =>
      widget.layoutService.minuteFromOffsetY(localDy - kNoteTimelineVPadding, pixelsPerMinute: widget.pixelsPerMinute);

  TimelineSlotRange _dragRange(double anchorY, double currentY) {
    final double rawAnchor = _rawMin(anchorY);
    final double rawCurrent = _rawMin(currentY);
    final int anchor = rawCurrent >= rawAnchor
        ? widget.layoutService.snapFloorMinute(rawAnchor)
        : widget.layoutService.snapMinute(rawAnchor);
    return widget.layoutService.computeDragCreateRange(
      anchorMinute: anchor,
      currentMinute: widget.layoutService.snapMinute(rawCurrent),
    );
  }

  void _clearDrag() {
    _isDragging = false;
    widget.onDragPreviewChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    return TimelineSlotSelectionSurface(
      key: const ValueKey<String>('note_timeline_blank_canvas'),
      cursor: SystemMouseCursors.click,
      onHoverLocalY: (double dy) {
        if (_isDragging) return;
        final int snapped = widget.layoutService.snapFloorMinute(_rawMin(dy));
        widget.onHoverRangeChanged(widget.layoutService.computeDropSchedule(snappedStartMinute: snapped));
      },
      onHoverExit: () => widget.onHoverRangeChanged(null),
      onBlankTap: (double dy) {
        final int snapped = widget.layoutService.snapFloorMinute(_rawMin(dy));
        widget.onSlotSelected(widget.layoutService.computeDropSchedule(snappedStartMinute: snapped));
      },
      onDragSelectUpdate: (double anchorY, double currentY) {
        _isDragging = true;
        widget.onDragPreviewChanged(_dragRange(anchorY, currentY));
      },
      onDragSelectEnd: (double anchorY, double endY) {
        final TimelineSlotRange created = _dragRange(anchorY, endY);
        _clearDrag();
        widget.onSlotSelected(created);
      },
      onDragSelectCancel: _clearDrag,
    );
  }
}
