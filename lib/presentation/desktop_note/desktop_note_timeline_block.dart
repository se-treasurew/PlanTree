import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/services/timeline_layout_service.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_color_mark.dart';
import '../widgets/threshold_draggable.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_timeline_parts.dart';
class DesktopNoteTimelineBlock extends StatefulWidget {
  const DesktopNoteTimelineBlock({
    super.key,
    required this.task, required this.displayRange, required this.blockHeight,
    required this.pixelsPerMinute, required this.layoutService,
    required this.onToggleDone, required this.onUnschedule, required this.onOpenInMainPanel,
    required this.onDeferNext, required this.onCancel, required this.onDelete,
    required this.onResizePreview, required this.onResizeCommit,
    this.allowDirectDrag = true, this.allowEdgeResize = true,
    this.dragCancelController, this.onDragStarted, this.onDragEnded, this.shouldSuppressContextMenu,
  });

  final DesktopNoteTaskEntry task;
  final TimelineSlotRange displayRange;
  final double blockHeight, pixelsPerMinute;
  final TimelineLayoutService layoutService;
  final VoidCallback onToggleDone, onUnschedule, onOpenInMainPanel, onDeferNext, onCancel, onDelete;
  final ValueChanged<TimelineSlotRange?> onResizePreview;
  final ValueChanged<TimelineSlotRange> onResizeCommit;
  final bool allowDirectDrag, allowEdgeResize;
  final TimelineDragCancelController? dragCancelController;
  final VoidCallback? onDragStarted, onDragEnded;
  final bool Function()? shouldSuppressContextMenu;

  @override
  State<DesktopNoteTimelineBlock> createState() =>
      _DesktopNoteTimelineBlockState();
}

class _DesktopNoteTimelineBlockState extends State<DesktopNoteTimelineBlock> {
  final DragGrabOffset _grabOffset = DragGrabOffset();
  bool _hovered = false;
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
    final int delta = widget.layoutService.snapMinute(
      (details.globalPosition.dy - _resizeStartGlobalDy) / widget.pixelsPerMinute,
      min: -1440, max: 1440,
    );
    final TimelineSlotRange next = isTop
        ? widget.layoutService.computeResizeTop(
            originalStartMinute: widget.task.startMinute!, originalEndMinute: widget.task.endMinute!,
            snappedNewStartMinute: widget.task.startMinute! + delta,
          )
        : widget.layoutService.computeResizeBottom(
            originalStartMinute: widget.task.startMinute!, originalEndMinute: widget.task.endMinute!,
            snappedNewEndMinute: widget.task.endMinute! + delta,
          );
    _activeResizeRange = next;
    widget.onResizePreview(next);
  }
  void _finishResize() {
    final TimelineSlotRange? committed = _activeResizeRange;
    _activeResizeRange = null; _resizeStartGlobalDy = 0;
    widget.onResizePreview(null);
    if (committed != null && (committed.startMinute != widget.task.startMinute || committed.endMinute != widget.task.endMinute)) {
      widget.onResizeCommit(committed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DesktopNoteTaskEntry task = widget.task;
    final TimelineSlotRange range = widget.displayRange;
    final bool isMicro = widget.blockHeight < 15.0;
    final bool isSingleLine = !isMicro && widget.blockHeight < 38.0;
    final bool muted = task.isDone || task.isCancelled;
    final String rangeText = PeriodFormatters.formatScheduleRange(range.startMinute, range.endMinute);
    final taskColor = task.color;
    final Color stripe = taskColor == null ? (muted ? tokens.textMuted : tokens.accentPrimary) : tokens.taskColor(taskColor);
    final Widget card = Semantics(label: taskColor == null ? null : '色标：${taskColorName(taskColor)}', child: MouseRegion(
      cursor: widget.allowDirectDrag ? SystemMouseCursors.grab : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: tokens.hoverDuration,
        decoration: BoxDecoration(
          color: isMicro
              ? (muted ? tokens.borderStrong : tokens.accentPrimary.withValues(alpha: _hovered ? 1.0 : 0.78))
              : (muted
                  ? (_hovered ? tokens.bgHover : tokens.bgCanvas)
                  : tokens.bgSelected.withValues(alpha: _hovered ? 0.95 : 0.62)),
          borderRadius: BorderRadius.circular(isMicro ? tokens.radiusSm : tokens.radiusMd),
          border: isMicro
              ? null
              : Border.all(
                  color: muted
                      ? (_hovered ? tokens.borderStrong : tokens.borderSubtle)
                      : tokens.accentPrimary.withValues(alpha: _hovered ? 0.72 : 0.28),
                  width: tokens.borderWidth,
                ),
        ),
        child: isMicro
            ? (taskColor == null ? const SizedBox.expand() : Align(alignment: AlignmentDirectional.centerStart, child: Container(width: 3, color: stripe)))
            : ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusMd - 1),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(width: 3, color: stripe),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: isSingleLine ? 0 : 3),
                        child: _buildBody(textTheme, tokens, muted, isSingleLine, rangeText),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    ));
    final Widget interactive = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent e) => _grabOffset.localY = e.localPosition.dy,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggleDone,
        onSecondaryTapUp: (TapUpDetails d) {
          if (widget.shouldSuppressContextMenu?.call() ?? false) return;
          unawaited(
            showDesktopNoteTaskMenu(
              context: context, globalPosition: d.globalPosition, task: task,
              onToggleDone: widget.onToggleDone, onUnschedule: widget.onUnschedule,
              onOpenInMainPanel: widget.onOpenInMainPanel, onDeferNext: widget.onDeferNext,
              onCancel: widget.onCancel, onDelete: widget.onDelete,
            ),
          );
        },
        child: isMicro ? Tooltip(message: '${task.title} ($rangeText)', child: card) : card,
      ),
    );

    final Widget body = widget.allowDirectDrag
        ? ThresholdDraggable<DesktopNoteDragData>(
            data: DesktopNoteDragData(
              task: task, fromTimeline: true,
              grabOffset: _grabOffset, cancelController: widget.dragCancelController,
            ),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: widget.onDragStarted,
            onDragEnd: (_) => widget.onDragEnded?.call(),
            feedback: DesktopNoteDragFeedback(text: '${task.title} ($rangeText)'),
            childWhenDragging: Opacity(opacity: 0.35, child: card),
            child: interactive,
          )
        : interactive;
    final bool showResize = widget.allowEdgeResize && widget.blockHeight >= 22.0;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        body,
        if (showResize && task.endMinute! >= TimelineLayoutService.minDurationMinutes)
          _buildResizeHandle(isTop: true),
        if (showResize && task.startMinute! + TimelineLayoutService.minDurationMinutes <= MinuteUtils.maxEndMinute)
          _buildResizeHandle(isTop: false),
      ],
    );
  }

  Widget _buildBody(
    TextTheme textTheme,
    AppTokens tokens,
    bool muted,
    bool isSingleLine,
    String rangeText,
  ) {
    final TextStyle titleStyle = (textTheme.labelSmall ?? const TextStyle())
        .copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      height: 1.1,
      color: muted ? tokens.textMuted : tokens.textPrimary,
      decoration: muted ? TextDecoration.lineThrough : TextDecoration.none,
    );
    final TextStyle timeStyle = AppTheme.tabular(
      (textTheme.labelSmall ?? const TextStyle()).copyWith(
        fontSize: 10,
        height: 1.1,
        color: tokens.textSecondary,
      ),
    );

    if (isSingleLine) {
      return Row(
        children: <Widget>[
          Expanded(child: Text(widget.task.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle)),
          const SizedBox(width: 4),
          Text(rangeText, maxLines: 1, style: timeStyle),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(widget.task.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle),
        const SizedBox(height: 1),
        Text(rangeText, maxLines: 1, overflow: TextOverflow.ellipsis, style: timeStyle),
      ],
    );
  }

  Widget _buildResizeHandle({required bool isTop}) {
    return Positioned(
      top: isTop ? 0 : null,
      bottom: isTop ? null : 0,
      left: 0,
      right: 0,
      height: 5,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeRow,
        child: GestureDetector(
          key: ValueKey<String>('note_tl_resize_${isTop ? 'top' : 'bottom'}_${widget.task.id}'),
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onVerticalDragStart: _startResize,
          onVerticalDragUpdate: (DragUpdateDetails d) => _updateResize(isTop: isTop, details: d),
          onVerticalDragEnd: (_) => _finishResize(),
          onVerticalDragCancel: () => widget.onResizePreview(null),
        ),
      ),
    );
  }
}
