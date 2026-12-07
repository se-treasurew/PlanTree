part of 'mobile_day_timeline.dart';

class _TimelineContent extends StatelessWidget {
  const _TimelineContent({
    required this.tasks,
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
    const double dayHeight = MinuteUtils.maxEndMinute * _pixelsPerMinute;
    final List<TimelineBlockLayout> blocks = _layout.layoutBlocks(tasks);
    return ColoredBox(
      color: tokens.bgSurface,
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
                      pixelsPerMinute: _pixelsPerMinute,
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
                for (final TimelineBlockLayout block in blocks)
                  _positionedBlock(block, labelWidth, verticalPadding, width),
                if (currentTime case final DateTime now)
                  TimelineCurrentTimeLine(
                    key: const ValueKey<String>('mobile_timeline_current_time'),
                    localNow: now,
                    labelWidth: labelWidth,
                    rightPadding: inset,
                    verticalPadding: verticalPadding,
                    pixelsPerMinute: _pixelsPerMinute,
                    layoutService: _layout,
                  ),
                if (preview case final TimelineSlotRange range)
                  TimelineRangePreviewOverlay(
                    key: const ValueKey<String>('mobile_timeline_preview'),
                    range: range,
                    trackWidth: width,
                    labelWidth: labelWidth,
                    verticalPadding: verticalPadding,
                    pixelsPerMinute: _pixelsPerMinute,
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
    TimelineBlockLayout block,
    double labelWidth,
    double padding,
    double width,
  ) {
    final double columnWidth = width / block.columnCount;
    return Positioned(
      key: ValueKey<String>('mobile_timeline_position_${block.task.id}'),
      left: labelWidth + block.columnIndex * columnWidth,
      top: padding + block.startMinute * _pixelsPerMinute,
      width: columnWidth,
      height: (block.endMinute - block.startMinute) * _pixelsPerMinute,
      child: _TimelineBlock(
        task: block.task,
        selected: selected?.id == block.task.id,
        onSelect: () => onSelect(block.task),
        onHold: (LongPressStartDetails details) =>
            onMoveStart(block.task, details.globalPosition.dy),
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
      top: verticalPadding + (minute * _pixelsPerMinute) - (target / 2),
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

class _TimelineBlock extends StatelessWidget {
  const _TimelineBlock({
    required this.task,
    required this.selected,
    required this.onSelect,
    required this.onHold,
    required this.onMove,
    required this.onFinish,
  });

  final TaskItem task;
  final bool selected;
  final VoidCallback onSelect, onFinish;
  final ValueChanged<LongPressStartDetails> onHold;
  final ValueChanged<double> onMove;
  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final String range = PeriodFormatters.formatScheduleRange(
      task.startMinute!,
      task.endMinute!,
    );
    final taskColor = task.color;
    final String colorLabel = taskColor == null ? '' : '，色标：${taskColorName(taskColor)}';
    return Semantics(
      label: '${task.title}，$range，${task.status.label}$colorLabel',
      button: true,
      selected: selected,
      onTap: onSelect,
      excludeSemantics: true,
      child: GestureDetector(
        key: ValueKey<String>('mobile_timeline_block_${task.id}'),
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: onSelect,
        onLongPressStart: onHold,
        onLongPressMoveUpdate: (LongPressMoveUpdateDetails details) =>
            onMove(details.globalPosition.dy),
        onLongPressEnd: (_) => onFinish(),
        child: Padding(
          padding: EdgeInsets.only(right: tokens.borderWidth),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: task.isTodo ? tokens.bgSelected : tokens.bgCanvas,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                width: tokens.borderWidth,
                color: selected ? tokens.accentPrimary : tokens.borderStrong,
              ),
            ),
            child: ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.space1),
                  child: TaskColorText(
                    task.title,
                    color: taskColor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: task.isTodo
                          ? tokens.textPrimary
                          : tokens.textSecondary,
                      decoration: task.isTodo
                          ? null
                          : TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
