import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_task_row.dart';

/// Quick-add + scheduled/unscheduled task list pane for the Desktop Note.
class DesktopNoteListPane extends StatelessWidget {
  const DesktopNoteListPane({
    super.key,
    required this.snapshot,
    required this.scheduled,
    required this.unscheduled,
    required this.hideCompleted,
    required this.quickAddController,
    required this.quickAddFocus,
    required this.inputFocused,
    required this.enableTimelineDrag,
    required this.onSubmitQuickAdd,
    required this.onToggleDone,
    required this.onUnscheduleTask,
    required this.onOpenInMainPanel,
    required this.onDeferTomorrow,
    required this.onCancelTask,
    required this.onDeleteTask,
  });

  final DesktopNoteSnapshot snapshot;
  final List<DesktopNoteTaskEntry> scheduled;
  final List<DesktopNoteTaskEntry> unscheduled;
  final bool hideCompleted;
  final TextEditingController quickAddController;
  final FocusNode quickAddFocus;
  final bool inputFocused;
  final bool enableTimelineDrag;
  final VoidCallback onSubmitQuickAdd;
  final void Function(DesktopNoteTaskEntry task) onToggleDone;
  final ValueChanged<String> onUnscheduleTask;
  final VoidCallback onOpenInMainPanel;
  final ValueChanged<String> onDeferTomorrow;
  final ValueChanged<String> onCancelTask;
  final ValueChanged<String> onDeleteTask;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasVisible = scheduled.isNotEmpty || unscheduled.isNotEmpty;
    final String hint = snapshot.isViewingToday
        ? '添加今日任务，回车保存…'
        : '添加 ${snapshot.dateLabel} 任务，回车保存…';

    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesktopNoteQuickAddBar(
          controller: quickAddController,
          focusNode: quickAddFocus,
          focused: inputFocused,
          hintText: hint,
          onSubmitted: onSubmitQuickAdd,
        ),
        Expanded(
          child: hasVisible
              ? _buildList(tokens, textTheme)
              : _buildEmptyState(tokens, textTheme),
        ),
      ],
    );

    if (!enableTimelineDrag) {
      return content;
    }

    return DragTarget<DesktopNoteDragData>(
      key: const ValueKey<String>('note_split_list_drop_target'),
      onWillAcceptWithDetails: (DragTargetDetails<DesktopNoteDragData> d) =>
          d.data.fromTimeline &&
          !(d.data.cancelController?.isCancelled ?? false),
      onAcceptWithDetails: (DragTargetDetails<DesktopNoteDragData> d) {
        if (d.data.cancelController?.consumeCancelled() ?? false) return;
        onUnscheduleTask(d.data.task.id);
      },
      builder: (BuildContext context, List<DesktopNoteDragData?> cand, _) {
        return ColoredBox(
          color: cand.isNotEmpty ? tokens.bgSelected : tokens.bgSurface,
          child: content,
        );
      },
    );
  }

  Widget _buildList(AppTokens tokens, TextTheme textTheme) {
    final bool showDivider = scheduled.isNotEmpty && unscheduled.isNotEmpty;
    return ListView(
      padding: EdgeInsets.symmetric(vertical: tokens.space1),
      children: <Widget>[
        if (showDivider)
          Padding(
            padding: EdgeInsets.fromLTRB(
              tokens.space3,
              tokens.space1,
              tokens.space3,
              2,
            ),
            child: Text(
              '已排期',
              style: textTheme.labelSmall?.copyWith(
                fontSize: 11,
                color: tokens.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        for (final DesktopNoteTaskEntry t in scheduled)
          _buildRow(t, enableDrag: false),
        if (showDivider)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space3,
              vertical: tokens.space1,
            ),
            child: Divider(
              height: tokens.borderWidth,
              thickness: tokens.borderWidth,
              color: tokens.borderSubtle,
            ),
          ),
        for (final DesktopNoteTaskEntry t in unscheduled)
          _buildRow(t, enableDrag: enableTimelineDrag),
      ],
    );
  }

  Widget _buildRow(DesktopNoteTaskEntry task, {required bool enableDrag}) {
    return DesktopNoteTaskRow(
      key: ValueKey<String>('note_task_${task.id}'),
      task: task,
      enableTimelineDrag: enableDrag,
      onToggleDone: () => onToggleDone(task),
      onUnschedule: task.isScheduled ? () => onUnscheduleTask(task.id) : null,
      onOpenInMainPanel: onOpenInMainPanel,
      onDeferTomorrow: () => onDeferTomorrow(task.id),
      onCancel: () => onCancelTask(task.id),
      onDelete: () => onDeleteTask(task.id),
    );
  }

  Widget _buildEmptyState(AppTokens tokens, TextTheme textTheme) {
    final bool allDoneHidden = hideCompleted && snapshot.doneCount > 0;
    final String dayWord = snapshot.isViewingToday ? '今日' : snapshot.dateLabel;
    final TextStyle baseBody = textTheme.bodyMedium ?? const TextStyle();
    return Center(
      child: Padding(
        padding: EdgeInsets.all(tokens.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              allDoneHidden
                  ? Icons.check_circle_outline_rounded
                  : Icons.wb_sunny_outlined,
              size: 24,
              color: allDoneHidden ? tokens.semanticDone : tokens.textMuted,
            ),
            SizedBox(height: tokens.space2),
            Text(
              allDoneHidden
                  ? '$dayWord ${snapshot.doneCount} 项任务已全部完成'
                  : '$dayWord暂无任务',
              textAlign: TextAlign.center,
              style: AppTheme.tabular(
                baseBody.copyWith(
                  color: tokens.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              allDoneHidden ? '可在左下角切换显示已完成项' : '在上方输入标题，回车即可记录',
              textAlign: TextAlign.center,
              style: textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
