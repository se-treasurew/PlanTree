import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_chrome.dart';

/// Compact horizontal tray shown above the single-column Desktop Note timeline.
///
/// Renders draggable chips for unscheduled TODO tasks so narrow-width note users
/// can still drag tasks directly onto the `00:00–24:00` timeline, and doubles as
/// a drop target to unschedule timeline blocks dragged upward.
class DesktopNoteUnscheduledTray extends StatelessWidget {
  const DesktopNoteUnscheduledTray({
    super.key,
    required this.unscheduledTasks,
    required this.onUnscheduleTask,
  });

  final List<DesktopNoteTaskEntry> unscheduledTasks;
  final ValueChanged<String> onUnscheduleTask;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TextStyle baseLabel = textTheme.labelSmall ?? const TextStyle();
    final List<DesktopNoteTaskEntry> todoUnscheduled = unscheduledTasks
        .where((DesktopNoteTaskEntry t) => !t.isDone)
        .toList();

    return DragTarget<DesktopNoteDragData>(
      key: const ValueKey<String>('note_unscheduled_tray'),
      onWillAcceptWithDetails:
          (DragTargetDetails<DesktopNoteDragData> details) =>
              details.data.fromTimeline,
      onAcceptWithDetails: (DragTargetDetails<DesktopNoteDragData> details) {
        onUnscheduleTask(details.data.task.id);
      },
      builder: (
        BuildContext context,
        List<DesktopNoteDragData?> candidateData,
        _,
      ) {
        final bool isDropHovered = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: tokens.hoverDuration,
          height: todoUnscheduled.isEmpty && !isDropHovered ? 28 : 36,
          padding: EdgeInsets.symmetric(horizontal: tokens.space2 + 2),
          decoration: BoxDecoration(
            color: isDropHovered ? tokens.bgSelected : tokens.bgCanvas,
            border: Border(
              bottom: BorderSide(
                color: isDropHovered
                    ? tokens.accentPrimary
                    : tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
          ),
          child: isDropHovered
              ? Center(
                  child: Text(
                    '松开以取消排期并移回清单',
                    style: baseLabel.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: tokens.accentPrimary,
                    ),
                  ),
                )
              : todoUnscheduled.isEmpty
                  ? Row(
                      children: <Widget>[
                        Icon(
                          Icons.touch_app_outlined,
                          size: 12,
                          color: tokens.textMuted,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            '单击或框选空白新建排期 · 拖块至此取消排期',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: baseLabel.copyWith(
                              fontSize: 10.5,
                              color: tokens.textMuted,
                            ),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: <Widget>[
                        Text(
                          '待排 ${todoUnscheduled.length}',
                          style: AppTheme.tabular(
                            baseLabel.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                        SizedBox(width: tokens.space2),
                        Expanded(
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: todoUnscheduled.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 6),
                            itemBuilder: (BuildContext context, int index) {
                              return Center(
                                child: _UnscheduledChip(
                                  task: todoUnscheduled[index],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
        );
      },
    );
  }
}

class _UnscheduledChip extends StatefulWidget {
  const _UnscheduledChip({required this.task});

  final DesktopNoteTaskEntry task;

  @override
  State<_UnscheduledChip> createState() => _UnscheduledChipState();
}

class _UnscheduledChipState extends State<_UnscheduledChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();

    final Widget pill = MouseRegion(
      cursor: SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: tokens.hoverDuration,
        constraints: const BoxConstraints(maxWidth: 132),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: _hovered ? tokens.bgSelected : tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: _hovered ? tokens.accentPrimary : tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.drag_indicator_rounded,
              size: 11,
              color: _hovered ? tokens.accentPrimary : tokens.textMuted,
            ),
            const SizedBox(width: 2),
            Flexible(
              child: Text(
                widget.task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: baseLabel.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: tokens.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Tooltip(
      message: '拖到下方时间轴排期（默认 30 分钟）',
      waitDuration: const Duration(milliseconds: 400),
      child: Draggable<DesktopNoteDragData>(
        key: ValueKey<String>('note_tray_chip_${widget.task.id}'),
        data: DesktopNoteDragData(task: widget.task, fromTimeline: false),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: Material(
          type: MaterialType.transparency,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 180),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tokens.bgSelected,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                color: tokens.accentPrimary,
                width: tokens.borderWidth,
              ),
            ),
            child: Text(
              widget.task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: baseLabel.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tokens.accentPrimary,
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: pill),
        child: pill,
      ),
    );
  }
}
