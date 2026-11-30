import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../../domain/services/timeline_layout_service.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_drag_data.dart';
import 'timeline_grid_painter.dart';
import 'timeline_overlays.dart';
import 'timeline_task_block.dart';

/// Optional right-side `00:00–24:00` day timeline pane scrolled to `08:00`.
///
/// Delegates all snapping, clamping, resize, and overlap column math to pure
/// Dart [TimelineLayoutService].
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
  static const double labelWidth = 52.0;
  static const double verticalPadding = 12.0;
  static const double rightPadding = 12.0;

  final List<TaskItem> scheduledTasks;
  final TimelineLayoutService layoutService;
  final bool isToday;
  final DateTime localNow;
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

  TimelineSlotRange? _dropPreview;
  int? _dragCreateAnchorMinute;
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
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  double _trackLocalDy(Offset globalOffset) {
    final RenderBox? box =
        _trackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) {
      return 0;
    }
    return box.globalToLocal(globalOffset).dy - DayTimelinePane.verticalPadding;
  }

  TimelineSlotRange _computeDropRange(TaskItem task, Offset globalOffset) {
    final double rawMin = widget.layoutService.minuteFromOffsetY(
      _trackLocalDy(globalOffset),
      pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
    );
    final int snapped = widget.layoutService.snapFloorMinute(rawMin);
    if (task.isScheduled) {
      return widget.layoutService.computeMoveSchedule(
        targetStartMinute: snapped,
        originalDurationMinutes: task.endMinute! - task.startMinute!,
      );
    }
    return widget.layoutService.computeDropSchedule(snappedStartMinute: snapped);
  }

  void _handleBlankTapUp(TapUpDetails details) {
    final double rawMin = widget.layoutService.minuteFromOffsetY(
      details.localPosition.dy - DayTimelinePane.verticalPadding,
      pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
    );
    final int snappedStart = widget.layoutService.snapFloorMinute(rawMin);
    final TimelineSlotRange range = widget.layoutService.computeDropSchedule(
      snappedStartMinute: snappedStart,
    );
    widget.onCreateScheduledSlot(range.startMinute, range.endMinute);
  }

  void _handleBlankDragStart(DragStartDetails details) {
    final double rawMin = widget.layoutService.minuteFromOffsetY(
      details.localPosition.dy - DayTimelinePane.verticalPadding,
      pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
    );
    final int anchor = widget.layoutService.snapFloorMinute(rawMin);
    setState(() {
      _dragCreateAnchorMinute = anchor;
      _dragCreatePreview = widget.layoutService.computeDragCreateRange(
        anchorMinute: anchor,
        currentMinute: anchor + TimelineLayoutService.minDurationMinutes,
      );
    });
  }

  void _handleBlankDragUpdate(DragUpdateDetails details) {
    final int? anchor = _dragCreateAnchorMinute;
    if (anchor == null) {
      return;
    }
    final double rawMin = widget.layoutService.minuteFromOffsetY(
      details.localPosition.dy - DayTimelinePane.verticalPadding,
      pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
    );
    final int current = widget.layoutService.snapMinute(rawMin);
    setState(() {
      _dragCreatePreview = widget.layoutService.computeDragCreateRange(
        anchorMinute: anchor,
        currentMinute: current,
      );
    });
  }

  void _handleBlankDragEnd(DragEndDetails _) {
    final TimelineSlotRange? created = _dragCreatePreview;
    setState(() {
      _dragCreateAnchorMinute = null;
      _dragCreatePreview = null;
    });
    if (created != null) {
      widget.onCreateScheduledSlot(created.startMinute, created.endMinute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final List<TimelineBlockLayout> blocks =
        widget.layoutService.layoutBlocks(widget.scheduledTasks);
    const double totalHeight =
        (1440 * DayTimelinePane.pixelsPerMinute) +
        (DayTimelinePane.verticalPadding * 2);

    return Container(
      key: const ValueKey<String>('day_timeline_pane'),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          left: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const TimelinePaneHeader(),
          Expanded(
            child: SingleChildScrollView(
              key: const ValueKey<String>('day_timeline_scroll'),
              controller: _scrollController,
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final double trackWidth = (constraints.maxWidth -
                          DayTimelinePane.labelWidth -
                          DayTimelinePane.rightPadding)
                      .clamp(80.0, double.infinity);
                  final TimelineSlotRange? activePreview =
                      _dragCreatePreview ?? _dropPreview;

                  return DragTarget<TaskDragData>(
                    key: const ValueKey<String>('timeline_drop_target'),
                    onWillAcceptWithDetails:
                        (DragTargetDetails<TaskDragData> details) =>
                            details.data.task.granularity == Granularity.day,
                    onMove: (DragTargetDetails<TaskDragData> details) {
                      final TimelineSlotRange next = _computeDropRange(
                        details.data.task,
                        details.offset,
                      );
                      if (_dropPreview != next) {
                        setState(() => _dropPreview = next);
                      }
                    },
                    onLeave: (_) => setState(() => _dropPreview = null),
                    onAcceptWithDetails:
                        (DragTargetDetails<TaskDragData> details) {
                      final TimelineSlotRange range = _computeDropRange(
                        details.data.task,
                        details.offset,
                      );
                      setState(() => _dropPreview = null);
                      widget.onScheduleTask(
                        details.data.task,
                        range.startMinute,
                        range.endMinute,
                      );
                    },
                    builder: (BuildContext context, _, _) {
                      return SizedBox(
                        key: _trackKey,
                        height: totalHeight,
                        width: constraints.maxWidth,
                        child: Stack(
                          children: <Widget>[
                            Positioned.fill(
                              child: CustomPaint(
                                painter: TimelineGridPainter(
                                  tokens: tokens,
                                  labelStyle: textTheme.labelSmall!,
                                  pixelsPerMinute:
                                      DayTimelinePane.pixelsPerMinute,
                                  labelWidth: DayTimelinePane.labelWidth,
                                  verticalPadding:
                                      DayTimelinePane.verticalPadding,
                                ),
                              ),
                            ),
                            Positioned(
                              left: DayTimelinePane.labelWidth,
                              right: DayTimelinePane.rightPadding,
                              top: 0,
                              bottom: 0,
                              child: GestureDetector(
                                key: const ValueKey<String>(
                                  'timeline_blank_canvas',
                                ),
                                behavior: HitTestBehavior.translucent,
                                onTapUp: _handleBlankTapUp,
                                onVerticalDragStart: _handleBlankDragStart,
                                onVerticalDragUpdate: _handleBlankDragUpdate,
                                onVerticalDragEnd: _handleBlankDragEnd,
                                onVerticalDragCancel: () => setState(() {
                                  _dragCreateAnchorMinute = null;
                                  _dragCreatePreview = null;
                                }),
                              ),
                            ),
                            if (activePreview != null)
                              TimelineRangePreviewOverlay(
                                range: activePreview,
                                trackWidth: trackWidth,
                                labelWidth: DayTimelinePane.labelWidth,
                                verticalPadding: DayTimelinePane.verticalPadding,
                                pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
                                layoutService: widget.layoutService,
                              ),
                            for (final TimelineBlockLayout block in blocks)
                              _buildPositionedBlock(block, trackWidth),
                            if (widget.isToday)
                              TimelineCurrentTimeLine(
                                localNow: widget.localNow,
                                labelWidth: DayTimelinePane.labelWidth,
                                rightPadding: DayTimelinePane.rightPadding,
                                verticalPadding: DayTimelinePane.verticalPadding,
                                pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
                                layoutService: widget.layoutService,
                              ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPositionedBlock(TimelineBlockLayout block, double trackWidth) {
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
          pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
        );
    final double height = (range.durationMinutes *
            DayTimelinePane.pixelsPerMinute)
        .clamp(15.0, 1440.0);

    return Positioned(
      key: ValueKey<String>('timeline_block_${block.task.id}'),
      left: left,
      top: top,
      width: colWidth,
      height: height,
      child: TimelineTaskBlock(
        task: block.task,
        displayRange: range,
        pixelsPerMinute: DayTimelinePane.pixelsPerMinute,
        layoutService: widget.layoutService,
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
