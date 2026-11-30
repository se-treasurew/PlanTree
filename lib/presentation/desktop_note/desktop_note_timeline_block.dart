import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/services/timeline_layout_service.dart';
import '../widgets/period_formatters.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_timeline_parts.dart';

/// Compact scheduled task block rendered inside the Desktop Note timeline.
class DesktopNoteTimelineBlock extends StatefulWidget {
  const DesktopNoteTimelineBlock({
    super.key,
    required this.task,
    required this.displayRange,
    required this.pixelsPerMinute,
    required this.layoutService,
    required this.onToggleDone,
    required this.onUnschedule,
    required this.onOpenInMainPanel,
    required this.onDeferNext,
    required this.onCancel,
    required this.onDelete,
    required this.onResizePreview,
    required this.onResizeCommit,
    this.shouldSuppressContextMenu,
  });

  final DesktopNoteTaskEntry task;
  final TimelineSlotRange displayRange;
  final double pixelsPerMinute;
  final TimelineLayoutService layoutService;
  final VoidCallback onToggleDone, onUnschedule, onOpenInMainPanel, onDeferNext, onCancel, onDelete;
  final ValueChanged<TimelineSlotRange?> onResizePreview;
  final ValueChanged<TimelineSlotRange> onResizeCommit;
  final bool Function()? shouldSuppressContextMenu;

  @override
  State<DesktopNoteTimelineBlock> createState() =>
      _DesktopNoteTimelineBlockState();
}

class _DesktopNoteTimelineBlockState extends State<DesktopNoteTimelineBlock> {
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
    final DesktopNoteTaskEntry task = widget.task;
    final TimelineSlotRange range = widget.displayRange;
    final bool isSingleLine = range.durationMinutes <= 45;
    final bool muted = task.isDone || task.isCancelled;
    final String rangeText = PeriodFormatters.formatScheduleRange(
      range.startMinute,
      range.endMinute,
    );

    final Widget card = MouseRegion(
      cursor: SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: tokens.hoverDuration,
        decoration: BoxDecoration(
          color: muted
              ? (_hovered ? tokens.bgHover : tokens.bgCanvas)
              : tokens.bgSelected.withValues(alpha: _hovered ? 0.95 : 0.62),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: muted
                ? (_hovered ? tokens.borderStrong : tokens.borderSubtle)
                : tokens.accentPrimary.withValues(alpha: _hovered ? 0.72 : 0.28),
            width: tokens.borderWidth,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(tokens.radiusMd - 1),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                width: 3,
                color: muted ? tokens.textMuted : tokens.accentPrimary,
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: isSingleLine ? 0 : 3,
                  ),
                  child: _buildBody(textTheme, tokens, muted, isSingleLine, rangeText),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Draggable<DesktopNoteDragData>(
          data: DesktopNoteDragData(task: task, fromTimeline: true),
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: DesktopNoteDragFeedback(text: '${task.title} ($rangeText)'),
          childWhenDragging: Opacity(opacity: 0.35, child: card),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onToggleDone,
            onSecondaryTapUp: (TapUpDetails d) {
              if (widget.shouldSuppressContextMenu?.call() ?? false) return;
              unawaited(
                showDesktopNoteTaskMenu(
                  context: context,
                  globalPosition: d.globalPosition,
                  task: task,
                  onToggleDone: widget.onToggleDone,
                  onUnschedule: widget.onUnschedule,
                  onOpenInMainPanel: widget.onOpenInMainPanel,
                  onDeferNext: widget.onDeferNext,
                  onCancel: widget.onCancel,
                  onDelete: widget.onDelete,
                ),
              );
            },
            child: card,
          ),
        ),
        _buildResizeHandle(isTop: true),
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
