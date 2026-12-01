import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../../domain/services/timeline_layout_service.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_drag_data.dart';
import '../../widgets/threshold_draggable.dart';
import '../../widgets/timeline_slot_selection_surface.dart';
import '../../widgets/timeline_zoom_controls.dart';
import 'timeline_grid_painter.dart';
import 'timeline_overlays.dart';
import 'timeline_task_block.dart';

/// Optional right-side `00:00–24:00` day timeline pane scrolled to `08:00`.
///
/// Delegates all snapping, clamping, resize, overlap column, and cursor-anchored
/// zoom math to pure Dart [TimelineLayoutService].
class DayTimelinePane extends StatefulWidget {
  const DayTimelinePane({
    super.key,
    required this.scheduledTasks,
    required this.layoutService,
    required this.isToday,
    required this.localNow,
    required this.onScheduleTask,
    required this.onCreateScheduledSlot,
    required this.onEditTask,
    required this.onToggleDone,
    this.zoomPanEnabled = true,
    this.showLeftBorder = true,
    this.dragLockThresholdPercent =
        TimelineLayoutService.defaultDragLockThresholdPercent,
    this.onOpenTree,
    this.onUnscheduleTask,
    this.onDeferNext,
    this.onDeferPick,
    this.onCopyNext,
    this.onCopyPick,
    this.onChangeStatus,
    this.onDeleteTask,
  });

  static const double pixelsPerMinute = 1.0;
  static const double minPixelsPerMinute = 0.20;
  static const double maxPixelsPerMinute = 2.5;
  static const double labelWidth = 52.0;
  static const double verticalPadding = 12.0;
  static const double rightPadding = 12.0;

  final List<TaskItem> scheduledTasks;
  final TimelineLayoutService layoutService;
  final bool isToday;
  final DateTime localNow;
  final bool zoomPanEnabled;
  final bool showLeftBorder;
  final int dragLockThresholdPercent;
  final void Function(TaskItem task, int startMinute, int endMinute)
      onScheduleTask;
  final void Function(int startMinute, int endMinute) onCreateScheduledSlot;
  final ValueChanged<TaskItem> onEditTask;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem>? onOpenTree;
  final ValueChanged<TaskItem>? onUnscheduleTask;
  final ValueChanged<TaskItem>? onDeferNext;
  final ValueChanged<TaskItem>? onDeferPick;
  final ValueChanged<TaskItem>? onCopyNext;
  final ValueChanged<TaskItem>? onCopyPick;
  final void Function(TaskItem task, TaskStatus status)? onChangeStatus;
  final ValueChanged<TaskItem>? onDeleteTask;

  @override
  State<DayTimelinePane> createState() => _DayTimelinePaneState();
}

class _DayTimelinePaneState extends State<DayTimelinePane> {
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
    final double currentOffset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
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
        const double target = TimelineLayoutService.defaultScrollMinute *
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

  TimelineSlotRange _computeDropRange(TaskDragData dragData, Offset globalOffset) {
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
    return widget.layoutService.computeDropSchedule(snappedStartMinute: snapped);
  }

  void _ensureDragCancelWatch() {
    if (!_dragCancelController.isActive && !_dragCancelController.isCancelled) {
      _dragCancelController.beginDrag(
        onCancelled: () {
          if (mounted) {
            setState(() => _dropPreview = null);
          }
        },
      );
    }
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

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final List<TimelineBlockLayout> blocks =
        widget.layoutService.layoutBlocks(widget.scheduledTasks);
    final double totalHeight =
        (1440 * _pixelsPerMinute) + (DayTimelinePane.verticalPadding * 2);
    final int scalePercent =
        (_pixelsPerMinute / DayTimelinePane.pixelsPerMinute * 100).round();
    final bool isDragLocked = widget.layoutService.isOverviewZoom(
      _pixelsPerMinute,
      defaultPpm: DayTimelinePane.pixelsPerMinute,
      lockThresholdPercent: widget.dragLockThresholdPercent,
    );
    final bool isDenseHeight = _pixelsPerMinute <
        (DayTimelinePane.pixelsPerMinute *
            TimelineLayoutService.overviewZoomRatioThreshold);

    return Container(
      key: const ValueKey<String>('day_timeline_pane'),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: widget.showLeftBorder
            ? Border(
                left: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TimelinePaneHeader(
            zoomPanEnabled: widget.zoomPanEnabled,
            isOverviewZoom: isDragLocked,
            dragLockThresholdPercent: widget.dragLockThresholdPercent,
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints viewport) {
                _lastViewportHeight = viewport.maxHeight;
                final double trackWidth = (viewport.maxWidth -
                        DayTimelinePane.labelWidth -
                        DayTimelinePane.rightPadding)
                    .clamp(80.0, double.infinity);
                final TimelineSlotRange? activePreview =
                    _dragCreatePreview ?? _dropPreview;

                return Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: TimelineZoomPanSurface(
                        enabled: widget.zoomPanEnabled,
                        rightDragGuard: _rightDragGuard,
                        onWheelZoom: _applyZoom,
                        onPanDeltaY: _panByDeltaY,
                        child: SingleChildScrollView(
                          key: const ValueKey<String>('day_timeline_scroll'),
                          controller: _scrollController,
                          physics: widget.zoomPanEnabled
                              ? const NeverScrollableScrollPhysics()
                              : null,
                          child: DragTarget<TaskDragData>(
                            key: const ValueKey<String>('timeline_drop_target'),
                            onWillAcceptWithDetails:
                                (DragTargetDetails<TaskDragData> details) =>
                                    details.data.task.granularity ==
                                        Granularity.day,
                            onMove: (DragTargetDetails<TaskDragData> details) {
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
                            },
                            onLeave: (_) => setState(() => _dropPreview = null),
                            onAcceptWithDetails:
                                (DragTargetDetails<TaskDragData> details) {
                              final bool wasCancelled =
                                  _dragCancelController.consumeCancelled();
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
                              widget.onScheduleTask(
                                task,
                                range.startMinute,
                                range.endMinute,
                              );
                            },
                            builder: (BuildContext context, _, _) {
                              return SizedBox(
                                key: _trackKey,
                                height: totalHeight,
                                width: viewport.maxWidth,
                                child: Stack(
                                  children: <Widget>[
                                    Positioned.fill(
                                      child: CustomPaint(
                                        painter: TimelineGridPainter(
                                          tokens: tokens,
                                          labelStyle: textTheme.labelSmall!,
                                          pixelsPerMinute: _pixelsPerMinute,
                                          labelWidth:
                                              DayTimelinePane.labelWidth,
                                          verticalPadding:
                                              DayTimelinePane.verticalPadding,
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      key: const ValueKey<String>(
                                        'day_timeline_canvas_slot',
                                      ),
                                      left: DayTimelinePane.labelWidth,
                                      right: DayTimelinePane.rightPadding,
                                      top: 0,
                                      bottom: 0,
                                      child: TimelineSlotSelectionSurface(
                                        key: const ValueKey<String>(
                                          'timeline_blank_canvas',
                                        ),
                                        onBlankTap: _handleBlankTap,
                                        onDragSelectUpdate:
                                            _handleBlankDragUpdate,
                                        onDragSelectEnd: _handleBlankDragEnd,
                                        onDragSelectCancel: () {
                                          if (_dragCreatePreview != null) {
                                            setState(
                                              () => _dragCreatePreview = null,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                    if (activePreview != null)
                                      TimelineRangePreviewOverlay(
                                        range: activePreview,
                                        trackWidth: trackWidth,
                                        labelWidth: DayTimelinePane.labelWidth,
                                        verticalPadding:
                                            DayTimelinePane.verticalPadding,
                                        pixelsPerMinute: _pixelsPerMinute,
                                        layoutService: widget.layoutService,
                                      ),
                                    for (final TimelineBlockLayout block
                                        in blocks)
                                      _buildPositionedBlock(
                                        block,
                                        trackWidth,
                                        isDragLocked: isDragLocked,
                                        isDenseHeight: isDenseHeight,
                                      ),
                                    if (widget.isToday)
                                      TimelineCurrentTimeLine(
                                        localNow: widget.localNow,
                                        labelWidth: DayTimelinePane.labelWidth,
                                        rightPadding:
                                            DayTimelinePane.rightPadding,
                                        verticalPadding:
                                            DayTimelinePane.verticalPadding,
                                        pixelsPerMinute: _pixelsPerMinute,
                                        layoutService: widget.layoutService,
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    if (widget.zoomPanEnabled)
                      Positioned(
                        right: tokens.space3,
                        bottom: tokens.space3,
                        child: TimelineZoomControlsBar(
                          keyPrefix: 'day_timeline',
                          scalePercent: scalePercent,
                          onZoomOut: () => _applyZoom(
                            1.0 / TimelineZoomPanSurface.wheelZoomStep,
                            _lastViewportHeight / 2,
                          ),
                          onReset: _resetZoomAndPosition,
                          onZoomIn: () => _applyZoom(
                            TimelineZoomPanSurface.wheelZoomStep,
                            _lastViewportHeight / 2,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPositionedBlock(
    TimelineBlockLayout block,
    double trackWidth, {
    required bool isDragLocked,
    required bool isDenseHeight,
  }) {
    final TimelineSlotRange range =
        (_resizingTaskId == block.task.id && _resizePreviewRange != null)
            ? _resizePreviewRange!
            : TimelineSlotRange(
                startMinute: block.startMinute,
                endMinute: block.endMinute,
              );
    const double colGap = 4.0;
    final double colWidth =
        (trackWidth - (colGap * (block.columnCount - 1))) / block.columnCount;
    final double left = DayTimelinePane.labelWidth +
        (block.columnIndex * (colWidth + colGap));
    final double top = DayTimelinePane.verticalPadding +
        widget.layoutService.offsetYFromMinute(
          range.startMinute,
          pixelsPerMinute: _pixelsPerMinute,
        );
    final double minHeight = isDenseHeight ? 6.0 : 15.0;
    final double height = (range.durationMinutes * _pixelsPerMinute)
        .clamp(minHeight, 1440.0 * _pixelsPerMinute);

    return Positioned(
      key: ValueKey<String>('timeline_block_${block.task.id}'),
      left: left,
      top: top,
      width: colWidth,
      height: height,
      child: TimelineTaskBlock(
        task: block.task,
        displayRange: range,
        blockHeight: height,
        pixelsPerMinute: _pixelsPerMinute,
        layoutService: widget.layoutService,
        allowDirectDrag: !isDragLocked,
        allowEdgeResize: !isDragLocked,
        dragCancelController: _dragCancelController,
        onDragStarted: () => _dragCancelController.beginDrag(
          onCancelled: () {
            if (mounted) {
              setState(() => _dropPreview = null);
            }
          },
        ),
        onDragEnded: _dragCancelController.endDrag,
        shouldSuppressContextMenu: _rightDragGuard.consumeSuppressed,
        onTap: () => widget.onEditTask(block.task),
        onToggleDone: () => widget.onToggleDone(block.task),
        onOpenTree: widget.onOpenTree == null
            ? null
            : () => widget.onOpenTree!(block.task),
        menuCallbacks: TaskContextMenuCallbacks(
          onToggleDone: () => widget.onToggleDone(block.task),
          onEdit: () => widget.onEditTask(block.task),
          onOpenTree: widget.onOpenTree == null
              ? null
              : () => widget.onOpenTree!(block.task),
          onUnschedule: widget.onUnscheduleTask == null
              ? null
              : () => widget.onUnscheduleTask!(block.task),
          onDeferNext: widget.onDeferNext == null
              ? null
              : () => widget.onDeferNext!(block.task),
          onDeferPick: widget.onDeferPick == null
              ? null
              : () => widget.onDeferPick!(block.task),
          onCopyNext: widget.onCopyNext == null
              ? null
              : () => widget.onCopyNext!(block.task),
          onCopyPick: widget.onCopyPick == null
              ? null
              : () => widget.onCopyPick!(block.task),
          onChangeStatus: widget.onChangeStatus == null
              ? null
              : (TaskStatus s) => widget.onChangeStatus!(block.task, s),
          onDelete: widget.onDeleteTask == null
              ? null
              : () => widget.onDeleteTask!(block.task),
        ),
        onResizePreview: (TimelineSlotRange? preview) {
          setState(() {
            _resizingTaskId = preview == null ? null : block.task.id;
            _resizePreviewRange = preview;
          });
        },
        onResizeCommit: (TimelineSlotRange committed) {
          widget.onScheduleTask(
            block.task,
            committed.startMinute,
            committed.endMinute,
          );
        },
      ),
    );
  }
}
