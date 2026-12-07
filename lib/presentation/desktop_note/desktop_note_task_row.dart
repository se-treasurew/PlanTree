import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../widgets/task_color_mark.dart';
import '../widgets/threshold_draggable.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_timeline_parts.dart';

/// Compact Linear Crisp Light task row tailored for the Desktop Note.
class DesktopNoteTaskRow extends StatefulWidget {
  const DesktopNoteTaskRow({
    super.key,
    required this.task,
    required this.onToggleDone,
    required this.onOpenInMainPanel,
    required this.onDeferTomorrow,
    required this.onCancel,
    required this.onDelete,
    this.onUnschedule,
    this.enableTimelineDrag = false,
  });

  final DesktopNoteTaskEntry task;
  final VoidCallback onToggleDone;
  final VoidCallback onOpenInMainPanel;
  final VoidCallback onDeferTomorrow;
  final VoidCallback onCancel;
  final VoidCallback onDelete;
  final VoidCallback? onUnschedule;
  final bool enableTimelineDrag;

  @override
  State<DesktopNoteTaskRow> createState() => _DesktopNoteTaskRowState();
}

class _DesktopNoteTaskRowState extends State<DesktopNoteTaskRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DesktopNoteTaskEntry task = widget.task;
    final bool hasParent =
        task.parentTitle != null && task.parentTitle!.isNotEmpty;
    final TextStyle baseLabel = textTheme.labelSmall ?? const TextStyle();

    final Widget rowContent = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggleDone,
        onSecondaryTapUp: (TapUpDetails d) => unawaited(
          showDesktopNoteTaskMenu(
            context: context,
            globalPosition: d.globalPosition,
            task: task,
            onToggleDone: widget.onToggleDone,
            onUnschedule: widget.onUnschedule,
            onOpenInMainPanel: widget.onOpenInMainPanel,
            onDeferNext: widget.onDeferTomorrow,
            onCancel: widget.onCancel,
            onDelete: widget.onDelete,
          ),
        ),
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6.5),
          decoration: BoxDecoration(
            color: _hovered ? tokens.bgHover : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: _NoteCheckbox(
                  key: ValueKey<String>('note_check_${task.id}'),
                  checked: task.isDone,
                  hovered: _hovered,
                ),
              ),
              SizedBox(width: tokens.space2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: <Widget>[
                        if (task.isScheduled)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: task.isDone
                                  ? tokens.bgHover
                                  : tokens.bgSelected,
                              borderRadius:
                                  BorderRadius.circular(tokens.radiusSm),
                            ),
                            child: Text(
                              '${MinuteUtils.formatMinuteOfDay(task.startMinute!)}'
                              '–${MinuteUtils.formatMinuteOfDay(task.endMinute!)}',
                              style: AppTheme.tabular(
                                baseLabel.copyWith(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: task.isDone
                                      ? tokens.textMuted
                                      : tokens.accentPrimary,
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: TaskColorText(
                            task.title,
                            color: task.color,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              fontSize: 13,
                              height: 1.35,
                              fontWeight: task.isDone
                                  ? FontWeight.w400
                                  : FontWeight.w500,
                              color: task.isDone
                                  ? tokens.textMuted
                                  : tokens.textPrimary,
                              decoration: task.isDone
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                              decorationColor: tokens.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (hasParent || task.deferCount > 0) ...<Widget>[
                      const SizedBox(height: 2),
                      Row(
                        children: <Widget>[
                          if (hasParent)
                            Flexible(
                              child: Text(
                                '↳ ${task.parentTitle}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: baseLabel.copyWith(
                                  fontSize: 11,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ),
                          if (task.deferCount > 0) ...<Widget>[
                            if (hasParent) SizedBox(width: tokens.space2),
                            Text(
                              '顺延×${task.deferCount}',
                              style: AppTheme.tabular(
                                baseLabel.copyWith(
                                  fontSize: 10.5,
                                  color: tokens.semanticOverdue,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!widget.enableTimelineDrag) {
      return rowContent;
    }
    return ThresholdDraggable<DesktopNoteDragData>(
      data: DesktopNoteDragData(task: task, fromTimeline: false),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: DesktopNoteDragFeedback(text: task.title),
      childWhenDragging: Opacity(opacity: 0.35, child: rowContent),
      child: rowContent,
    );
  }
}

class _NoteCheckbox extends StatelessWidget {
  const _NoteCheckbox({super.key, required this.checked, required this.hovered});
  final bool checked;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return AnimatedContainer(
      duration: tokens.hoverDuration,
      width: 15,
      height: 15,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: checked ? tokens.semanticDone : tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: Border.all(
          color: checked
              ? tokens.semanticDone
              : (hovered ? tokens.accentPrimary : tokens.borderStrong),
          width: 1.2,
        ),
      ),
      child: checked
          ? Icon(Icons.check_rounded, size: 11, color: tokens.bgSurface)
          : null,
    );
  }
}
