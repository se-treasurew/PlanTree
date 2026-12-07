import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/timeline_layout_service.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_drag_data.dart';
import '../../widgets/threshold_draggable.dart';
import 'timeline_task_card.dart';

/// Single positioned scheduled task block on [DayTimelinePane].
///
/// Supports clicking to edit, right-clicking for full context menu (including
/// unscheduling), threshold-guarded dragging to move or unschedule back to the
/// center list, and top/bottom 6px handles to resize in 15m steps.
class TimelineTaskBlock extends StatefulWidget {
  const TimelineTaskBlock({
    super.key,
    required this.task,
    required this.displayRange,
    required this.blockHeight,
    required this.pixelsPerMinute,
    required this.layoutService,
    required this.onTap,
    required this.onToggleDone,
    required this.onResizePreview,
    required this.onResizeCommit,
    this.allowDirectDrag = true,
    this.allowEdgeResize = true,
    this.dragCancelController,
    this.onDragStarted,
    this.onDragEnded,
    this.onOpenTree,
    this.menuCallbacks,
    this.shouldSuppressContextMenu,
  });

  final TaskItem task;
  final TimelineSlotRange displayRange;
  final double blockHeight;
  final double pixelsPerMinute;
  final TimelineLayoutService layoutService;
  final VoidCallback onTap;
  final VoidCallback onToggleDone;
  final ValueChanged<TimelineSlotRange?> onResizePreview;
  final ValueChanged<TimelineSlotRange> onResizeCommit;
  final bool allowDirectDrag;
  final bool allowEdgeResize;
  final TimelineDragCancelController? dragCancelController;
  final VoidCallback? onDragStarted;
  final VoidCallback? onDragEnded;
  final VoidCallback? onOpenTree;
  final TaskContextMenuCallbacks? menuCallbacks;
  final bool Function()? shouldSuppressContextMenu;

  @override
  State<TimelineTaskBlock> createState() => _TimelineTaskBlockState();
}

class _TimelineTaskBlockState extends State<TimelineTaskBlock> {
  final DragGrabOffset _grabOffset = DragGrabOffset();
  double _resizeStartGlobalDy = 0;
  TimelineSlotRange? _activeResizeRange;

  void _startResize(DragStartDetails details) {
    _resizeStartGlobalDy = details.globalPosition.dy;
    _activeResizeRange = TimelineSlotRange(
      startMinute: widget.task.startMinute!,
      endMinute: widget.task.endMinute!,
    );
  }

  void _updateResize({required bool isTop, required DragUpdateDetails details}) {
    final double totalDy = details.globalPosition.dy - _resizeStartGlobalDy;
    final int deltaMinutes = widget.layoutService.snapMinute(
      totalDy / widget.pixelsPerMinute,
      min: -1440,
      max: 1440,
    );
    final TimelineSlotRange next = isTop
        ? widget.layoutService.computeResizeTop(
            originalStartMinute: widget.task.startMinute!,
            originalEndMinute: widget.task.endMinute!,
            snappedNewStartMinute: widget.task.startMinute! + deltaMinutes,
          )
        : widget.layoutService.computeResizeBottom(
            originalStartMinute: widget.task.startMinute!,
            originalEndMinute: widget.task.endMinute!,
            snappedNewEndMinute: widget.task.endMinute! + deltaMinutes,
          );
    _activeResizeRange = next;
    widget.onResizePreview(next);
  }

  void _finishResize() {
    final TimelineSlotRange? committed = _activeResizeRange;
    _activeResizeRange = null;
    _resizeStartGlobalDy = 0;
    widget.onResizePreview(null);
    if (committed != null &&
        (committed.startMinute != widget.task.startMinute ||
            committed.endMinute != widget.task.endMinute)) {
      widget.onResizeCommit(committed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem task = widget.task;
    final TimelineSlotRange range = widget.displayRange;
    final bool isMicro = widget.blockHeight < 15.0;
    final bool isSingleLine = !isMicro && widget.blockHeight < 44.0;
    final String rangeText = PeriodFormatters.formatScheduleRange(
      range.startMinute,
      range.endMinute,
    );

    final Widget blockCard = TimelineTaskCard(
      task: task,
      rangeText: rangeText,
      isMicro: isMicro,
      isSingleLine: isSingleLine,
      allowDirectDrag: widget.allowDirectDrag,
      onOpenTree: widget.onOpenTree,
    );

    final Widget interactiveCard = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent e) =>
          _grabOffset.localY = e.localPosition.dy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTap: widget.onToggleDone,
        onSecondaryTapUp: (TapUpDetails details) {
          if (widget.shouldSuppressContextMenu?.call() ?? false) {
            return;
          }
          showTaskContextMenu(
            context: context,
            globalPosition: details.globalPosition,
            task: task,
            callbacks: widget.menuCallbacks ??
                TaskContextMenuCallbacks(
                  onToggleDone: widget.onToggleDone,
                  onEdit: widget.onTap,
                  onOpenTree: widget.onOpenTree,
                ),
          );
        },
        child: isMicro
            ? Tooltip(
                message: '${task.title} ($rangeText)',
                waitDuration: const Duration(milliseconds: 180),
                child: blockCard,
              )
            : blockCard,
      ),
    );

    final Widget body = widget.allowDirectDrag
        ? ThresholdDraggable<TaskDragData>(
            data: TaskDragData(
              task: task,
              fromTimeline: true,
              grabOffset: _grabOffset,
              cancelController: widget.dragCancelController,
            ),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: widget.onDragStarted,
            onDragEnd: (_) => widget.onDragEnded?.call(),
            feedback: Material(
              type: MaterialType.transparency,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 220),
                padding: EdgeInsets.symmetric(
                  horizontal: tokens.space2,
                  vertical: tokens.space1,
                ),
                decoration: BoxDecoration(
                  color: tokens.bgSelected,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(
                    color: tokens.accentPrimary,
                    width: tokens.borderWidth,
                  ),
                ),
                child: Text(
                  '${task.title} ($rangeText)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.tabular(
                    textTheme.labelSmall!.copyWith(color: tokens.accentPrimary),
                  ),
                ),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: blockCard),
            child: interactiveCard,
          )
        : interactiveCard;

    final bool showResize =
        widget.allowEdgeResize && widget.blockHeight >= 22.0;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        body,
        if (showResize) _buildResizeHandle(isTop: true),
        if (showResize) _buildResizeHandle(isTop: false),
      ],
    );
  }

  Widget _buildResizeHandle({required bool isTop}) {
    return Positioned(
      top: isTop ? 0 : null,
      bottom: isTop ? null : 0,
      left: 0,
      right: 0,
      height: 6,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeRow,
        child: GestureDetector(
          key: ValueKey<String>(
            'timeline_resize_${isTop ? 'top' : 'bottom'}_${widget.task.id}',
          ),
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onVerticalDragStart: _startResize,
          onVerticalDragUpdate: (DragUpdateDetails d) =>
              _updateResize(isTop: isTop, details: d),
          onVerticalDragEnd: (_) => _finishResize(),
          onVerticalDragCancel: () => widget.onResizePreview(null),
        ),
      ),
    );
  }
}
