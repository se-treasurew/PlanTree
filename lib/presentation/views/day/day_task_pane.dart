import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/overdue_day_page.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../widgets/overdue_collapsible_bar.dart';
import '../../widgets/task_tile.dart';

/// Center pane of Day View hosting the quick-add input bar, selected day's
/// task list, and the default-collapsed progressive overdue bar.
class DayTaskPane extends StatefulWidget {
  const DayTaskPane({
    super.key,
    required this.dayTasks,
    required this.tasksById,
    required this.isSelectedDayPast,
    required this.focusSignal,
    required this.overduePage,
    required this.overdueExpanded,
    required this.onQuickCreate,
    required this.onToggleDone,
    required this.onEditTask,
    required this.onDeferNext,
    required this.onDeferPick,
    required this.onCopyNext,
    required this.onCopyPick,
    required this.onChangeStatus,
    required this.onDeleteTask,
    required this.onToggleOverdueExpanded,
    required this.onLoadMoreOverdue,
    required this.onOverdueCatchUp,
    required this.onOverdueDeferToday,
    required this.onOverdueDeferPick,
    required this.onOverdueCancel,
    required this.timelineEnabled,
    required this.onUnscheduleTask,
    this.onOpenTree,
  });

  final List<TaskItem> dayTasks;
  final Map<String, TaskItem> tasksById;
  final bool isSelectedDayPast;
  final int focusSignal;
  final OverdueDayPage overduePage;
  final bool overdueExpanded;
  final Future<void> Function(String title) onQuickCreate;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem> onEditTask;
  final ValueChanged<TaskItem> onDeferNext;
  final ValueChanged<TaskItem> onDeferPick;
  final ValueChanged<TaskItem> onCopyNext;
  final ValueChanged<TaskItem> onCopyPick;
  final void Function(TaskItem task, TaskStatus status) onChangeStatus;
  final ValueChanged<TaskItem> onDeleteTask;
  final VoidCallback onToggleOverdueExpanded;
  final VoidCallback onLoadMoreOverdue;
  final ValueChanged<TaskItem> onOverdueCatchUp;
  final ValueChanged<TaskItem> onOverdueDeferToday;
  final ValueChanged<TaskItem> onOverdueDeferPick;
  final ValueChanged<TaskItem> onOverdueCancel;
  final bool timelineEnabled;
  final ValueChanged<TaskItem> onUnscheduleTask;
  final ValueChanged<TaskItem>? onOpenTree;

  @override
  State<DayTaskPane> createState() => _DayTaskPaneState();
}

class _DayTaskPaneState extends State<DayTaskPane> {
  final TextEditingController _quickAddController = TextEditingController();
  final FocusNode _quickAddFocusNode = FocusNode();

  @override
  void didUpdateWidget(covariant DayTaskPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusSignal != oldWidget.focusSignal) {
      _quickAddFocusNode.requestFocus();
    }
  }

  @override
  void dispose() {
    _quickAddController.dispose();
    _quickAddFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submitQuickAdd() async {
    final String trimmed = _quickAddController.text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    _quickAddController.clear();
    await widget.onQuickCreate(trimmed);
    if (mounted) {
      _quickAddFocusNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final List<TaskItem> activeTasks =
        widget.dayTasks.where((TaskItem t) => t.isTodo).toList();
    final List<TaskItem> finishedTasks =
        widget.dayTasks.where((TaskItem t) => !t.isTodo).toList();

    return DragTarget<TaskItem>(
      key: const ValueKey<String>('unschedule_drop_zone'),
      onWillAcceptWithDetails: (DragTargetDetails<TaskItem> details) =>
          widget.timelineEnabled && details.data.isScheduled,
      onAcceptWithDetails: (DragTargetDetails<TaskItem> details) =>
          widget.onUnscheduleTask(details.data),
      builder: (
        BuildContext context,
        List<TaskItem?> candidateData,
        List<dynamic> rejectedData,
      ) {
        final bool isUnscheduleHover = candidateData.isNotEmpty;
        return ColoredBox(
          color: tokens.bgSurface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (isUnscheduleHover)
                Container(
                  margin: EdgeInsets.fromLTRB(
                    tokens.space4,
                    tokens.space3,
                    tokens.space4,
                    0,
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space3,
                    vertical: tokens.space2,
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
                    '松开以取消排期，移回无时间清单',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.accentPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  tokens.space4,
                  tokens.space4,
                  tokens.space4,
                  tokens.space3,
                ),
                child: TextField(
                  key: const ValueKey<String>('day_quick_add_input'),
                  controller: _quickAddController,
                  focusNode: _quickAddFocusNode,
                  style: textTheme.bodyMedium,
                  decoration: InputDecoration(
                    hintText: '快速添加当日任务，按 Enter 确认 (Ctrl+N)',
                    prefixIcon: Icon(
                      Icons.add,
                      size: 16,
                      color: tokens.textMuted,
                    ),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                  ),
                  onSubmitted: (_) => _submitQuickAdd(),
                ),
              ),
              Expanded(
                child: widget.dayTasks.isEmpty
                    ? Center(
                        child: Text(
                          widget.timelineEnabled
                              ? '暂无无时间任务，可快速录入或将右侧时间块拖回此处'
                              : '当日暂无任务，可在上方快速录入或点击「新建任务」',
                          textAlign: TextAlign.center,
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.textMuted,
                          ),
                        ),
                      )
                    : ListView(
                        padding: EdgeInsets.symmetric(horizontal: tokens.space3),
                        children: <Widget>[
                          for (final TaskItem task in activeTasks)
                            _buildTile(task),
                          if (finishedTasks.isNotEmpty) ...<Widget>[
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                tokens.space2,
                                tokens.space4,
                                tokens.space2,
                                tokens.space2,
                              ),
                              child: Text(
                                '已完成 / 已取消 (${finishedTasks.length})',
                                style: AppTheme.tabular(textTheme.titleSmall!),
                              ),
                            ),
                            for (final TaskItem task in finishedTasks)
                              _buildTile(task),
                          ],
                          SizedBox(height: tokens.space4),
                        ],
                      ),
              ),
              OverdueCollapsibleBar(
                page: widget.overduePage,
                expanded: widget.overdueExpanded,
                onToggleExpanded: widget.onToggleOverdueExpanded,
                onLoadMore: widget.onLoadMoreOverdue,
                onCompleteCatchUp: widget.onOverdueCatchUp,
                onDeferToToday: widget.onOverdueDeferToday,
                onDeferPickDate: widget.onOverdueDeferPick,
                onCancelTask: widget.onOverdueCancel,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTile(TaskItem task) {
    final TaskItem? parent =
        task.parentId == null ? null : widget.tasksById[task.parentId!];
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: TaskTile(
        key: ValueKey<String>('day_task_${task.id}'),
        task: task,
        parentTask: parent,
        isOverdue: widget.isSelectedDayPast && task.isTodo,
        draggable: true,
        onToggleDone: () => widget.onToggleDone(task),
        onEdit: () => widget.onEditTask(task),
        onDeferNext: () => widget.onDeferNext(task),
        onDeferPick: () => widget.onDeferPick(task),
        onCopyNext: () => widget.onCopyNext(task),
        onCopyPick: () => widget.onCopyPick(task),
        onChangeStatus: (TaskStatus s) => widget.onChangeStatus(task, s),
        onDelete: () => widget.onDeleteTask(task),
        onOpenTree: widget.onOpenTree == null
            ? null
            : () => widget.onOpenTree!(task),
      ),
    );
  }
}
