part of 'day_timeline_pane.dart';

extension _DayTimelineTrack on _DayTimelinePaneState {
  Widget _buildTrack(
    BuildContext context, {
    required double totalHeight,
    required double viewportWidth,
    required double trackWidth,
    required TimelineSlotRange? activePreview,
    required List<TimelineBlockLayout> blocks,
    required bool isDragLocked,
    required bool isDenseHeight,
  }) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return SizedBox(
      key: _trackKey,
      height: totalHeight,
      width: viewportWidth,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: TimelineGridPainter(
                tokens: tokens,
                labelStyle: textTheme.labelSmall!,
                pixelsPerMinute: _pixelsPerMinute,
                labelWidth: DayTimelinePane.labelWidth,
                verticalPadding: DayTimelinePane.verticalPadding,
              ),
            ),
          ),
          Positioned(
            key: const ValueKey<String>('day_timeline_canvas_slot'),
            left: DayTimelinePane.labelWidth,
            right: DayTimelinePane.rightPadding,
            top: 0,
            bottom: 0,
            child: TimelineSlotSelectionSurface(
              key: const ValueKey<String>('timeline_blank_canvas'),
              onBlankTap: _handleBlankTap,
              onDragSelectUpdate: _handleBlankDragUpdate,
              onDragSelectEnd: _handleBlankDragEnd,
              onDragSelectCancel: _cancelBlankDrag,
            ),
          ),
          if (activePreview != null)
            TimelineRangePreviewOverlay(
              range: activePreview,
              trackWidth: trackWidth,
              labelWidth: DayTimelinePane.labelWidth,
              verticalPadding: DayTimelinePane.verticalPadding,
              pixelsPerMinute: _pixelsPerMinute,
              layoutService: widget.layoutService,
            ),
          for (final TimelineBlockLayout block in blocks)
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
              rightPadding: DayTimelinePane.rightPadding,
              verticalPadding: DayTimelinePane.verticalPadding,
              pixelsPerMinute: _pixelsPerMinute,
              layoutService: widget.layoutService,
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
    // A dense overlap must leave positive width for every task.
    final double colGap = (trackWidth / block.columnCount / 4).clamp(0.0, 4.0);
    final double colWidth =
        (trackWidth - (colGap * (block.columnCount - 1))) / block.columnCount;
    final double left =
        DayTimelinePane.labelWidth + (block.columnIndex * (colWidth + colGap));
    final double top =
        DayTimelinePane.verticalPadding +
        widget.layoutService.offsetYFromMinute(
          range.startMinute,
          pixelsPerMinute: _pixelsPerMinute,
        );
    final double minHeight = isDenseHeight ? 6.0 : 15.0;
    final double height = (range.durationMinutes * _pixelsPerMinute).clamp(
      minHeight,
      1440.0 * _pixelsPerMinute,
    );

    return Positioned(
      key: ValueKey<String>('timeline_block_${block.task.id}'),
      left: left,
      top: top,
      width: colWidth,
      height: height,
      child: TimelineTaskBlock(
        task: block.task,
        isOverdue: const TaskLifecycleService().isOverdue(
          block.task,
          widget.localNow,
        ),
        displayRange: range,
        blockHeight: height,
        pixelsPerMinute: _pixelsPerMinute,
        layoutService: widget.layoutService,
        allowDirectDrag: !isDragLocked,
        allowEdgeResize: !isDragLocked,
        dragCancelController: _dragCancelController,
        onDragStarted: _startTaskDrag,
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
        onResizePreview: (preview) => _previewResize(block.task.id, preview),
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
