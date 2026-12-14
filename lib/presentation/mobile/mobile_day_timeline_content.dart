part of 'mobile_day_timeline.dart';

class _TimelineContent extends StatelessWidget {
  const _TimelineContent({
    required this.tasks,
    required this.pixelsPerMinute,
    required this.now,
    required this.currentTime,
    required this.selected,
    required this.preview,
    required this.onBlankTap,
    required this.onBlankHold,
    required this.onSelect,
    required this.onMoveStart,
    required this.onResizeStart,
    required this.onEdit,
    required this.onMove,
    required this.onFinish,
    required this.onCancel,
  });

  final List<TaskItem> tasks;
  final double pixelsPerMinute;
  final DateTime now;
  final DateTime? currentTime;
  final TaskItem? selected;
  final TimelineSlotRange? preview;
  final ValueChanged<double>? onBlankTap;
  final ValueChanged<LongPressStartDetails> onBlankHold;
  final ValueChanged<TaskItem> onSelect;
  final void Function(TaskItem task, double globalY) onMoveStart;
  final void Function(TaskItem task, bool start, double globalY) onResizeStart;
  final ValueChanged<TaskItem> onEdit;
  final ValueChanged<double> onMove;
  final VoidCallback onFinish;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final double inset = tokens.space3;
    final double verticalPadding = tokens.space6;
    final double labelWidth = tokens.space6 * 2;
    final double dayHeight = MinuteUtils.maxEndMinute * pixelsPerMinute;
    final blocks = _layout.layoutTouchBlocks(
      tasks,
      pixelsPerMinute: pixelsPerMinute,
    );
    return ColoredBox(
      color: tokens.bgSunken,
      child: SizedBox(
        height: dayHeight + verticalPadding * 2,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = (constraints.maxWidth - labelWidth - inset)
                .clamp(0.0, constraints.maxWidth);
            return Stack(
              children: <Widget>[
                Positioned.fill(
                  right: inset,
                  child: CustomPaint(
                    painter: TimelineGridPainter(
                      tokens: tokens,
                      labelStyle: Theme.of(context).textTheme.labelSmall!,
                      pixelsPerMinute: pixelsPerMinute,
                      labelWidth: labelWidth,
                      verticalPadding: verticalPadding,
                    ),
                  ),
                ),
                Positioned(
                  left: labelWidth,
                  top: verticalPadding,
                  width: width,
                  height: dayHeight,
                  child: RawGestureDetector(
                    key: const ValueKey<String>('mobile_timeline_blank'),
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    gestures: _blankTimelineGestures(
                      context,
                      onBlankTap,
                      onBlankHold,
                      onMove,
                      onFinish,
                    ),
                  ),
                ),
                for (final TimelinePositionedItem<TaskItem> block in blocks)
                  _positionedBlock(block, labelWidth, verticalPadding, width),
                if (currentTime case final DateTime now)
                  TimelineCurrentTimeLine(
                    key: const ValueKey<String>('mobile_timeline_current_time'),
                    localNow: now,
                    labelWidth: labelWidth,
                    rightPadding: inset,
                    verticalPadding: verticalPadding,
                    pixelsPerMinute: pixelsPerMinute,
                    layoutService: _layout,
                  ),
                if (preview case final TimelineSlotRange range)
                  TimelineRangePreviewOverlay(
                    key: const ValueKey<String>('mobile_timeline_preview'),
                    range: range,
                    trackWidth: width,
                    labelWidth: labelWidth,
                    verticalPadding: verticalPadding,
                    pixelsPerMinute: pixelsPerMinute,
                    layoutService: _layout,
                  ),
                if (selected case final TaskItem task) ...<Widget>[
                  _positionedHandle(task, true, verticalPadding, inset),
                  _positionedHandle(task, false, verticalPadding, inset),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _positionedBlock(
    TimelinePositionedItem<TaskItem> block,
    double labelWidth,
    double padding,
    double width,
  ) {
    final double columnWidth = width / block.columnCount;
    final double gap = (columnWidth / 4).clamp(0.0, 4.0);
    return Positioned(
      key: ValueKey<String>('mobile_timeline_position_${block.item.id}'),
      left: labelWidth + block.columnIndex * columnWidth + gap / 2,
      top: padding + block.startMinute * pixelsPerMinute,
      width: columnWidth - gap,
      height: (block.endMinute - block.startMinute) * pixelsPerMinute,
      child: _TimelineBlock(
        task: block.item,
        overdue: const TaskLifecycleService().isOverdue(block.item, now),
        selected: selected?.id == block.item.id,
        onSelect: () => onSelect(block.item),
        onHold: (LongPressStartDetails details) =>
            onMoveStart(block.item, details.globalPosition.dy),
        onMove: onMove,
        onFinish: onFinish,
      ),
    );
  }

  Widget _positionedHandle(
    TaskItem task,
    bool start,
    double verticalPadding,
    double inset,
  ) {
    const int minDuration = TimelineLayoutService.minDurationMinutes;
    const double target = 48;
    final int minute = start ? task.startMinute! : task.endMinute!;
    final bool canResize = start
        ? task.endMinute! >= minDuration
        : task.startMinute! <= MinuteUtils.maxEndMinute - minDuration;
    return Positioned(
      right: start ? inset + target : inset,
      top: verticalPadding + (minute * pixelsPerMinute) - (target / 2),
      width: target,
      height: target,
      child: _ResizeHandle(
        key: ValueKey<String>(
          start ? 'mobile_timeline_resize_start' : 'mobile_timeline_resize_end',
        ),
        label: start ? '开始' : '结束',
        onEdit: () => onEdit(task),
        onStart: canResize ? (double y) => onResizeStart(task, start, y) : null,
        onMove: onMove,
        onFinish: onFinish,
        onCancel: onCancel,
      ),
    );
  }
}
