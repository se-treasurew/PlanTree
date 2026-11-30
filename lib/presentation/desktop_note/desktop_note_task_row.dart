import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../widgets/instant_context_menu.dart';

enum _NoteTaskAction { toggleDone, openMain, deferTomorrow, cancel, delete }

/// Compact Linear Crisp Light task row tailored for the Desktop Today Note.
class DesktopNoteTaskRow extends StatefulWidget {
  const DesktopNoteTaskRow({
    super.key,
    required this.task,
    required this.onToggleDone,
    required this.onOpenInMainPanel,
    required this.onDeferTomorrow,
    required this.onCancel,
    required this.onDelete,
  });

  final DesktopNoteTaskEntry task;
  final VoidCallback onToggleDone;
  final VoidCallback onOpenInMainPanel;
  final VoidCallback onDeferTomorrow;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  State<DesktopNoteTaskRow> createState() => _DesktopNoteTaskRowState();
}

class _DesktopNoteTaskRowState extends State<DesktopNoteTaskRow> {
  bool _hovered = false;

  Future<void> _showContextMenu(Offset globalPosition) async {
    final DesktopNoteTaskEntry task = widget.task;
    final _NoteTaskAction? selected =
        await showInstantContextMenu<_NoteTaskAction>(
      context: context,
      globalPosition: globalPosition,
      entries: <InstantMenuEntry<_NoteTaskAction>>[
        InstantMenuActionItem<_NoteTaskAction>(
          value: _NoteTaskAction.toggleDone,
          icon: task.isDone ? Icons.replay_rounded : Icons.check_rounded,
          label: task.isDone ? '恢复为待办' : '标记完成',
        ),
        const InstantMenuActionItem<_NoteTaskAction>(
          value: _NoteTaskAction.openMain,
          icon: Icons.open_in_new_rounded,
          label: '在主面板查看',
        ),
        if (!task.isDone)
          const InstantMenuActionItem<_NoteTaskAction>(
            value: _NoteTaskAction.deferTomorrow,
            icon: Icons.schedule_send_outlined,
            label: '顺延至明天',
          ),
        const InstantMenuDivider<_NoteTaskAction>(),
        const InstantMenuActionItem<_NoteTaskAction>(
          value: _NoteTaskAction.cancel,
          icon: Icons.block_outlined,
          label: '取消任务',
        ),
        const InstantMenuActionItem<_NoteTaskAction>(
          value: _NoteTaskAction.delete,
          icon: Icons.delete_outline,
          label: '删除任务',
          isDanger: true,
        ),
      ],
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case _NoteTaskAction.toggleDone: widget.onToggleDone();
      case _NoteTaskAction.openMain: widget.onOpenInMainPanel();
      case _NoteTaskAction.deferTomorrow: widget.onDeferTomorrow();
      case _NoteTaskAction.cancel: widget.onCancel();
      case _NoteTaskAction.delete: widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DesktopNoteTaskEntry task = widget.task;
    final bool hasParent =
        task.parentTitle != null && task.parentTitle!.isNotEmpty;
    final TextStyle baseLabel = textTheme.labelSmall ?? const TextStyle();

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggleDone,
        onSecondaryTapUp: (TapUpDetails d) =>
            unawaited(_showContextMenu(d.globalPosition)),
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: EdgeInsets.symmetric(horizontal: tokens.space3, vertical: 7),
          color: _hovered ? tokens.bgHover : tokens.bgSurface,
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
                          child: Text(
                            task.title,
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
