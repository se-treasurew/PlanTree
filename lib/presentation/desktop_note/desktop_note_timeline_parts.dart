import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/services/timeline_layout_service.dart';
import '../widgets/instant_context_menu.dart';
import '../widgets/period_formatters.dart';

/// Shared 0ms right-click menu for Desktop Note task rows and timeline blocks.
Future<void> showDesktopNoteTaskMenu({
  required BuildContext context,
  required Offset globalPosition,
  required DesktopNoteTaskEntry task,
  required VoidCallback onToggleDone,
  required VoidCallback onOpenInMainPanel,
  required VoidCallback onDeferNext,
  required VoidCallback onCancel,
  required VoidCallback onDelete,
  VoidCallback? onUnschedule,
}) async {
  final _DesktopNoteMenuAction? choice =
      await showInstantContextMenu<_DesktopNoteMenuAction>(
    context: context,
    globalPosition: globalPosition,
    entries: <InstantMenuEntry<_DesktopNoteMenuAction>>[
      InstantMenuActionItem<_DesktopNoteMenuAction>(
        value: _DesktopNoteMenuAction.toggleDone,
        icon: task.isDone ? Icons.replay_rounded : Icons.check_rounded,
        label: task.isDone ? '恢复为待办' : '标记完成',
      ),
      if (task.isScheduled && onUnschedule != null)
        const InstantMenuActionItem<_DesktopNoteMenuAction>(
          value: _DesktopNoteMenuAction.unschedule,
          icon: Icons.event_busy_outlined,
          label: '取消排期',
        ),
      const InstantMenuActionItem<_DesktopNoteMenuAction>(
        value: _DesktopNoteMenuAction.openMain,
        icon: Icons.open_in_new_rounded,
        label: '在主面板查看',
      ),
      if (!task.isDone)
        const InstantMenuActionItem<_DesktopNoteMenuAction>(
          value: _DesktopNoteMenuAction.deferNext,
          icon: Icons.schedule_send_outlined,
          label: '顺延至次日',
        ),
      const InstantMenuDivider<_DesktopNoteMenuAction>(),
      const InstantMenuActionItem<_DesktopNoteMenuAction>(
        value: _DesktopNoteMenuAction.cancel,
        icon: Icons.block_outlined,
        label: '取消任务',
      ),
      const InstantMenuActionItem<_DesktopNoteMenuAction>(
        value: _DesktopNoteMenuAction.delete,
        icon: Icons.delete_outline,
        label: '删除任务',
        isDanger: true,
      ),
    ],
  );
  if (choice == null) return;
  switch (choice) {
    case _DesktopNoteMenuAction.toggleDone: onToggleDone();
    case _DesktopNoteMenuAction.unschedule: onUnschedule?.call();
    case _DesktopNoteMenuAction.openMain: onOpenInMainPanel();
    case _DesktopNoteMenuAction.deferNext: onDeferNext();
    case _DesktopNoteMenuAction.cancel: onCancel();
    case _DesktopNoteMenuAction.delete: onDelete();
  }
}

enum _DesktopNoteMenuAction {
  toggleDone,
  unschedule,
  openMain,
  deferNext,
  cancel,
  delete,
}

/// Lightweight inline scheduled-task creation bar revealed when tapping or
/// drag-selecting a blank slot inside the Desktop Note timeline.
class DesktopNoteTimelineCreateBar extends StatelessWidget {
  const DesktopNoteTimelineCreateBar({
    super.key,
    required this.range,
    required this.controller,
    required this.focusNode,
    required this.onCommit,
    required this.onCancel,
  });

  final TimelineSlotRange range;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onCommit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String rangeText = PeriodFormatters.formatScheduleRange(
      range.startMinute,
      range.endMinute,
    );

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): onCancel,
      },
      child: Container(
        height: 36,
        padding: EdgeInsets.symmetric(horizontal: tokens.space2 + 2),
        decoration: BoxDecoration(
          color: tokens.bgSelected,
          border: Border(
            bottom: BorderSide(
              color: tokens.accentPrimary,
              width: tokens.borderWidth,
            ),
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: tokens.bgSurface,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                border: Border.all(
                  color: tokens.accentPrimary,
                  width: tokens.borderWidth,
                ),
              ),
              child: Text(
                rangeText,
                style: AppTheme.tabular(
                  (textTheme.labelSmall ?? const TextStyle()).copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: tokens.accentPrimary,
                  ),
                ),
              ),
            ),
            SizedBox(width: tokens.space2),
            Expanded(
              child: TextField(
                key: const ValueKey<String>('note_timeline_create_input'),
                controller: controller,
                focusNode: focusNode,
                style: textTheme.bodyMedium?.copyWith(fontSize: 12.5),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => onCommit(),
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  hintText: '输入排期任务标题，回车创建…',
                  hintStyle: textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    color: tokens.textMuted,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 6),
                ),
              ),
            ),
            GestureDetector(
              key: const ValueKey<String>('note_timeline_create_cancel'),
              behavior: HitTestBehavior.opaque,
              onTap: onCancel,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: tokens.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared crisp drag feedback pill for Desktop Note list rows and blocks.
class DesktopNoteDragFeedback extends StatelessWidget {
  const DesktopNoteDragFeedback({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 195),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
        decoration: BoxDecoration(
          color: tokens.bgSelected,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: tokens.accentPrimary,
            width: tokens.borderWidth,
          ),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabular(
            baseLabel.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: tokens.accentPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
