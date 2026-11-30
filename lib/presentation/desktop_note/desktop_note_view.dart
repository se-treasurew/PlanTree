import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_header.dart';
import 'desktop_note_task_row.dart';

/// Complete bespoke Desktop Today Note card view rendering strictly today's
/// tasks with inline quick-add, scheduled/unscheduled separation, local
/// completed-task filtering, and a compact overdue badge linking to Main Panel.
class DesktopNoteView extends StatefulWidget {
  const DesktopNoteView({
    super.key,
    required this.snapshot,
    required this.onStartDrag,
    required this.onQuickAdd,
    required this.onToggleDone,
    required this.onDeferTomorrow,
    required this.onCancelTask,
    required this.onDeleteTask,
    required this.onToggleAlwaysOnTop,
    required this.onToggleLocked,
    required this.onCycleOpacity,
    required this.onOpenMainPanel,
    required this.onCloseNote,
  });

  final DesktopNoteSnapshot snapshot;
  final VoidCallback onStartDrag;
  final ValueChanged<String> onQuickAdd;
  final void Function(DesktopNoteTaskEntry task) onToggleDone;
  final ValueChanged<String> onDeferTomorrow;
  final ValueChanged<String> onCancelTask;
  final ValueChanged<String> onDeleteTask;
  final VoidCallback onToggleAlwaysOnTop;
  final VoidCallback onToggleLocked;
  final VoidCallback onCycleOpacity;
  final void Function({bool jumpToDay}) onOpenMainPanel;
  final VoidCallback onCloseNote;

  @override
  State<DesktopNoteView> createState() => _DesktopNoteViewState();
}

class _DesktopNoteViewState extends State<DesktopNoteView> {
  final TextEditingController _quickAddController = TextEditingController();
  final FocusNode _quickAddFocus = FocusNode();
  bool _hideCompleted = false;
  bool _inputFocused = false;

  @override
  void initState() {
    super.initState();
    _quickAddFocus.addListener(() {
      if (mounted) {
        setState(() => _inputFocused = _quickAddFocus.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _quickAddController.dispose();
    _quickAddFocus.dispose();
    super.dispose();
  }

  void _submitQuickAdd() {
    final String text = _quickAddController.text.trim();
    if (text.isEmpty) {
      return;
    }
    widget.onQuickAdd(text);
    _quickAddController.clear();
    _quickAddFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DesktopNoteSnapshot snapshot = widget.snapshot;

    final List<DesktopNoteTaskEntry> scheduled = snapshot.scheduledTasks
        .where((DesktopNoteTaskEntry t) => !_hideCompleted || !t.isDone)
        .toList();
    final List<DesktopNoteTaskEntry> unscheduled = snapshot.unscheduledTasks
        .where((DesktopNoteTaskEntry t) => !_hideCompleted || !t.isDone)
        .toList();
    final bool hasVisibleTasks = scheduled.isNotEmpty || unscheduled.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border.all(
          color: tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesktopNoteHeader(
            snapshot: snapshot,
            onStartDrag: widget.onStartDrag,
            onToggleAlwaysOnTop: widget.onToggleAlwaysOnTop,
            onToggleLocked: widget.onToggleLocked,
            onCycleOpacity: widget.onCycleOpacity,
            onOpenMainPanel: () => widget.onOpenMainPanel(jumpToDay: false),
            onCloseNote: widget.onCloseNote,
          ),
          DesktopNoteQuickAddBar(
            controller: _quickAddController,
            focusNode: _quickAddFocus,
            focused: _inputFocused,
            onSubmitted: _submitQuickAdd,
          ),
          Expanded(
            child: hasVisibleTasks
                ? _buildTaskList(tokens, textTheme, scheduled, unscheduled)
                : _buildEmptyState(tokens, textTheme),
          ),
          DesktopNoteFooterBar(
            doneCount: snapshot.doneCount,
            overdueCount: snapshot.overdueCount,
            hideCompleted: _hideCompleted,
            onToggleHideCompleted: () =>
                setState(() => _hideCompleted = !_hideCompleted),
            onOpenOverdueInMainPanel: () =>
                widget.onOpenMainPanel(jumpToDay: true),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskList(
    AppTokens tokens,
    TextTheme textTheme,
    List<DesktopNoteTaskEntry> scheduled,
    List<DesktopNoteTaskEntry> unscheduled,
  ) {
    final bool showSectionHeader =
        scheduled.isNotEmpty && unscheduled.isNotEmpty;
    return ListView(
      padding: EdgeInsets.symmetric(vertical: tokens.space1),
      children: <Widget>[
        if (showSectionHeader)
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
        for (final DesktopNoteTaskEntry task in scheduled) _buildRow(task),
        if (showSectionHeader)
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
        for (final DesktopNoteTaskEntry task in unscheduled) _buildRow(task),
      ],
    );
  }

  Widget _buildRow(DesktopNoteTaskEntry task) {
    return DesktopNoteTaskRow(
      key: ValueKey<String>('note_task_${task.id}'),
      task: task,
      onToggleDone: () => widget.onToggleDone(task),
      onOpenInMainPanel: () => widget.onOpenMainPanel(jumpToDay: true),
      onDeferTomorrow: () => widget.onDeferTomorrow(task.id),
      onCancel: () => widget.onCancelTask(task.id),
      onDelete: () => widget.onDeleteTask(task.id),
    );
  }

  Widget _buildEmptyState(AppTokens tokens, TextTheme textTheme) {
    final bool allDoneHidden =
        _hideCompleted && widget.snapshot.doneCount > 0;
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
                  ? '今日 ${widget.snapshot.doneCount} 项任务已全部完成'
                  : '今日暂无任务',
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
