import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_note_bounds_store.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_chrome.dart';
import 'desktop_note_header.dart';
import 'desktop_note_list_pane.dart';
import 'desktop_note_nav_bar.dart';
import 'desktop_note_timeline.dart';
import 'desktop_note_unscheduled_tray.dart';

/// Complete bespoke Desktop Note view supporting date switching, jump-to-today,
/// and three responsive layouts (`list` / `timeline` / `split`).
class DesktopNoteView extends StatefulWidget {
  const DesktopNoteView({
    super.key,
    required this.snapshot,
    required this.onStartDrag,
    required this.onShiftDate,
    required this.onGoToday,
    required this.onSelectViewMode,
    required this.onQuickAdd,
    required this.onCreateScheduledTask,
    required this.onScheduleTask,
    required this.onUnscheduleTask,
    required this.onToggleDone,
    required this.onDeferTomorrow,
    required this.onCancelTask,
    required this.onDeleteTask,
    required this.onToggleAlwaysOnTop,
    required this.onToggleLocked,
    required this.onCycleOpacity,
    required this.onOpenMainPanel,
    required this.onCloseNote,
    this.localClock,
  });

  final DesktopNoteSnapshot snapshot;
  final VoidCallback onStartDrag;
  final ValueChanged<int> onShiftDate;
  final VoidCallback onGoToday;
  final ValueChanged<DesktopNoteViewMode> onSelectViewMode;
  final ValueChanged<String> onQuickAdd;
  final void Function(String title, int startMinute, int endMinute)
      onCreateScheduledTask;
  final void Function(String taskId, int startMinute, int endMinute)
      onScheduleTask;
  final ValueChanged<String> onUnscheduleTask;
  final void Function(DesktopNoteTaskEntry task) onToggleDone;
  final ValueChanged<String> onDeferTomorrow;
  final ValueChanged<String> onCancelTask;
  final ValueChanged<String> onDeleteTask;
  final VoidCallback onToggleAlwaysOnTop;
  final VoidCallback onToggleLocked;
  final VoidCallback onCycleOpacity;
  final void Function({bool jumpToDay, bool openToday}) onOpenMainPanel;
  final VoidCallback onCloseNote;
  final DateTime Function()? localClock;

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
      if (mounted) setState(() => _inputFocused = _quickAddFocus.hasFocus);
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
    if (text.isEmpty) return;
    widget.onQuickAdd(text);
    _quickAddController.clear();
    _quickAddFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final DesktopNoteSnapshot snapshot = widget.snapshot;

    final List<DesktopNoteTaskEntry> scheduled = snapshot.scheduledTasks
        .where((DesktopNoteTaskEntry t) => !_hideCompleted || !t.isDone)
        .toList();
    final List<DesktopNoteTaskEntry> unscheduled = snapshot.unscheduledTasks
        .where((DesktopNoteTaskEntry t) => !_hideCompleted || !t.isDone)
        .toList();

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () =>
            widget.onShiftDate(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () =>
            widget.onShiftDate(1),
        const SingleActivator(LogicalKeyboardKey.keyT, control: true):
            widget.onGoToday,
      },
      child: Focus(
        autofocus: true,
        child: Container(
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
                onOpenMainPanel: () =>
                    widget.onOpenMainPanel(jumpToDay: true, openToday: false),
                onCloseNote: widget.onCloseNote,
              ),
              DesktopNoteNavBar(
                snapshot: snapshot,
                onShiftDate: widget.onShiftDate,
                onGoToday: widget.onGoToday,
                onSelectViewMode: widget.onSelectViewMode,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final DesktopNoteViewMode effectiveMode =
                        (snapshot.viewMode == DesktopNoteViewMode.split &&
                                constraints.maxWidth <
                                    DesktopNoteWindowState.splitCollapseThresholdWidth)
                            ? DesktopNoteViewMode.list
                            : snapshot.viewMode;
                    return switch (effectiveMode) {
                      DesktopNoteViewMode.list =>
                        _buildList(scheduled, unscheduled, enableTimelineDrag: false),
                      DesktopNoteViewMode.timeline => Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            DesktopNoteUnscheduledTray(
                              unscheduledTasks: unscheduled,
                              onUnscheduleTask: widget.onUnscheduleTask,
                            ),
                            Expanded(child: _buildTimeline(scheduled)),
                          ],
                        ),
                      DesktopNoteViewMode.split => Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            SizedBox(
                              width: (constraints.maxWidth * 0.45).clamp(220.0, 320.0),
                              child: _buildList(scheduled, unscheduled, enableTimelineDrag: true),
                            ),
                            Container(width: tokens.borderWidth, color: tokens.borderSubtle),
                            Expanded(child: _buildTimeline(scheduled)),
                          ],
                        ),
                    };
                  },
                ),
              ),
              DesktopNoteFooterBar(
                doneCount: snapshot.doneCount,
                overdueCount: snapshot.overdueCount,
                hideCompleted: _hideCompleted,
                statusLabel: _footerStatusLabel(snapshot, scheduled.length),
                onToggleHideCompleted: () => setState(() => _hideCompleted = !_hideCompleted),
                onOpenOverdueInMainPanel: () =>
                    widget.onOpenMainPanel(jumpToDay: true, openToday: true),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _footerStatusLabel(DesktopNoteSnapshot s, int schedCount) {
    if (s.viewMode == DesktopNoteViewMode.timeline) {
      return schedCount == 0 ? '单击或框选空白新建排期' : '已排 $schedCount 项 · 单击空白新建';
    }
    if (s.activeTotalCount == 0) {
      return s.isViewingToday ? '回车快速添加今日任务' : '回车添加到 ${s.dateLabel}';
    }
    return '共 ${s.activeTotalCount} 项';
  }

  Widget _buildList(
    List<DesktopNoteTaskEntry> scheduled,
    List<DesktopNoteTaskEntry> unscheduled, {
    required bool enableTimelineDrag,
  }) {
    return DesktopNoteListPane(
      snapshot: widget.snapshot,
      scheduled: scheduled,
      unscheduled: unscheduled,
      hideCompleted: _hideCompleted,
      quickAddController: _quickAddController,
      quickAddFocus: _quickAddFocus,
      inputFocused: _inputFocused,
      enableTimelineDrag: enableTimelineDrag,
      onSubmitQuickAdd: _submitQuickAdd,
      onToggleDone: widget.onToggleDone,
      onUnscheduleTask: widget.onUnscheduleTask,
      onOpenInMainPanel: () =>
          widget.onOpenMainPanel(jumpToDay: true, openToday: false),
      onDeferTomorrow: widget.onDeferTomorrow,
      onCancelTask: widget.onCancelTask,
      onDeleteTask: widget.onDeleteTask,
    );
  }

  Widget _buildTimeline(List<DesktopNoteTaskEntry> scheduled) {
    return DesktopNoteTimeline(
      selectedDateKey: widget.snapshot.effectiveDateKey,
      isViewingToday: widget.snapshot.isViewingToday,
      scheduledTasks: scheduled,
      onScheduleTask: widget.onScheduleTask,
      onCreateScheduledTask: widget.onCreateScheduledTask,
      onUnscheduleTask: widget.onUnscheduleTask,
      onToggleDone: widget.onToggleDone,
      onOpenInMainPanel: () =>
          widget.onOpenMainPanel(jumpToDay: true, openToday: false),
      onDeferNext: widget.onDeferTomorrow,
      onCancelTask: widget.onCancelTask,
      onDeleteTask: widget.onDeleteTask,
      localClock: widget.localClock,
    );
  }
}
