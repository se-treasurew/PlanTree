import 'package:material_ui/material_ui.dart';

import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import 'instant_context_menu.dart';
import 'period_formatters.dart';

/// Unified context-menu actions available across all task cards, rows, pills,
/// timeline blocks, and goal tree nodes.
enum TaskMenuAction {
  toggleSubtree,
  toggleDone,
  edit,
  openTree,
  reparent,
  unschedule,
  deferCurrent,
  deferNext,
  deferPick,
  copyNext,
  copyPick,
  toggleCancel,
  delete,
}

/// Optional callbacks supplied by any task surface when opening a right-click
/// context menu. Only actions with non-null callbacks are displayed.
class TaskContextMenuCallbacks {
  const TaskContextMenuCallbacks({
    this.isSubtreeCollapsed,
    this.onToggleSubtree,
    this.onToggleDone,
    this.onEdit,
    this.onOpenTree,
    this.onReparent,
    this.onUnschedule,
    this.onDeferCurrent,
    this.currentPeriodKey,
    this.onDeferNext,
    this.onDeferPick,
    this.onCopyNext,
    this.onCopyPick,
    this.onChangeStatus,
    this.onDelete,
  });

  final bool? isSubtreeCollapsed;
  final VoidCallback? onToggleSubtree;
  final VoidCallback? onToggleDone;
  final VoidCallback? onEdit;
  final VoidCallback? onOpenTree;
  final VoidCallback? onReparent;
  final VoidCallback? onUnschedule;
  final VoidCallback? onDeferCurrent;
  final String? currentPeriodKey;
  final VoidCallback? onDeferNext;
  final VoidCallback? onDeferPick;
  final VoidCallback? onCopyNext;
  final VoidCallback? onCopyPick;
  final ValueChanged<TaskStatus>? onChangeStatus;
  final VoidCallback? onDelete;
}

/// Builds Crisp Light menu entries dynamically based on [task] and [callbacks].
List<InstantMenuEntry<TaskMenuAction>> buildTaskMenuEntries({
  required TaskItem task,
  required TaskContextMenuCallbacks callbacks,
}) {
  final String nextLabel = PeriodFormatters.nextName(task.granularity);
  final List<InstantMenuEntry<TaskMenuAction>> items =
      <InstantMenuEntry<TaskMenuAction>>[];

  if (callbacks.onToggleSubtree != null) {
    final bool collapsed = callbacks.isSubtreeCollapsed ?? false;
    items.add(
      InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.toggleSubtree,
        icon: collapsed ? Icons.unfold_more : Icons.unfold_less,
        label: collapsed ? '展开子树' : '折叠子树',
      ),
    );
  }
  if (callbacks.onToggleDone != null) {
    items.add(
      InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.toggleDone,
        icon: task.isDone ? Icons.undo : Icons.check_circle_outline,
        label: task.isDone ? '恢复为待办' : '标记已完成',
      ),
    );
  }
  if (callbacks.onEdit != null) {
    items.add(
      const InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.edit,
        icon: Icons.edit_outlined,
        label: '编辑任务',
      ),
    );
  }
  if (callbacks.onOpenTree != null) {
    items.add(
      const InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.openTree,
        icon: Icons.account_tree_outlined,
        label: '查看关联复盘树',
      ),
    );
  }
  if (callbacks.onReparent != null && task.granularity != Granularity.year) {
    items.add(
      const InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.reparent,
        icon: Icons.drive_file_move_outlined,
        label: '重新挂载父任务…',
      ),
    );
  }
  if (callbacks.onUnschedule != null && task.isScheduled) {
    items.add(
      const InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.unschedule,
        icon: Icons.schedule_outlined,
        label: '取消排期',
      ),
    );
  }

  final bool hasScheduleOps = callbacks.onDeferCurrent != null ||
      callbacks.onDeferNext != null ||
      callbacks.onDeferPick != null ||
      callbacks.onCopyNext != null ||
      callbacks.onCopyPick != null;
  if (items.isNotEmpty && hasScheduleOps) {
    items.add(const InstantMenuDivider<TaskMenuAction>());
  }

  if (task.isTodo && callbacks.onDeferCurrent != null) {
    items.add(
      InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.deferCurrent,
        icon: Icons.today_outlined,
        label: '顺延至${PeriodFormatters.currentName(task.granularity)}',
      ),
    );
  }
  if (task.isTodo && callbacks.onDeferNext != null) {
    items.add(
      InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.deferNext,
        icon: Icons.arrow_forward,
        label: callbacks.currentPeriodKey == task.periodKey
            ? '顺延至$nextLabel'
            : '顺延至${task.granularity.shiftPeriodKey(task.periodKey, 1)}',
      ),
    );
  }
  if (task.isTodo && callbacks.onDeferPick != null) {
    items.add(
      const InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.deferPick,
        icon: Icons.event_repeat,
        label: '顺延至指定周期…',
      ),
    );
  }
  if (callbacks.onCopyNext != null) {
    items.add(
      InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.copyNext,
        icon: Icons.content_copy,
        label: '复制至$nextLabel',
      ),
    );
  }
  if (callbacks.onCopyPick != null) {
    items.add(
      const InstantMenuActionItem<TaskMenuAction>(
        value: TaskMenuAction.copyPick,
        icon: Icons.copy_all_outlined,
        label: '复制至指定周期…',
      ),
    );
  }

  if (callbacks.onChangeStatus != null || callbacks.onDelete != null) {
    if (items.isNotEmpty) {
      items.add(const InstantMenuDivider<TaskMenuAction>());
    }
    if (callbacks.onChangeStatus != null) {
      items.add(
        InstantMenuActionItem<TaskMenuAction>(
          value: TaskMenuAction.toggleCancel,
          icon: task.isCancelled ? Icons.restore : Icons.block_outlined,
          label: task.isCancelled ? '恢复为待办' : '取消任务',
        ),
      );
    }
    if (callbacks.onDelete != null) {
      items.add(
        const InstantMenuActionItem<TaskMenuAction>(
          value: TaskMenuAction.delete,
          icon: Icons.delete_outline,
          label: '删除任务',
          isDanger: true,
        ),
      );
    }
  }

  return items;
}

/// Dispatches a selected [TaskMenuAction] against [callbacks].
void dispatchTaskMenuAction(
  TaskMenuAction action, {
  required TaskItem task,
  required TaskContextMenuCallbacks callbacks,
}) {
  switch (action) {
    case TaskMenuAction.toggleSubtree:
      callbacks.onToggleSubtree?.call();
    case TaskMenuAction.toggleDone:
      callbacks.onToggleDone?.call();
    case TaskMenuAction.edit:
      callbacks.onEdit?.call();
    case TaskMenuAction.openTree:
      callbacks.onOpenTree?.call();
    case TaskMenuAction.reparent:
      callbacks.onReparent?.call();
    case TaskMenuAction.unschedule:
      callbacks.onUnschedule?.call();
    case TaskMenuAction.deferCurrent:
      callbacks.onDeferCurrent?.call();
    case TaskMenuAction.deferNext:
      callbacks.onDeferNext?.call();
    case TaskMenuAction.deferPick:
      callbacks.onDeferPick?.call();
    case TaskMenuAction.copyNext:
      callbacks.onCopyNext?.call();
    case TaskMenuAction.copyPick:
      callbacks.onCopyPick?.call();
    case TaskMenuAction.toggleCancel:
      callbacks.onChangeStatus?.call(
        task.isCancelled ? TaskStatus.todo : TaskStatus.cancelled,
      );
    case TaskMenuAction.delete:
      callbacks.onDelete?.call();
  }
}

/// Opens an instant, zero-stagger Linear context menu anchored at
/// [globalPosition].
Future<void> showTaskContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required TaskItem task,
  required TaskContextMenuCallbacks callbacks,
}) async {
  final List<InstantMenuEntry<TaskMenuAction>> entries = buildTaskMenuEntries(
    task: task,
    callbacks: callbacks,
  );
  if (entries.isEmpty) {
    return;
  }

  final TaskMenuAction? selected = await showInstantContextMenu<TaskMenuAction>(
    context: context,
    globalPosition: globalPosition,
    entries: entries,
  );
  if (selected != null) {
    dispatchTaskMenuAction(selected, task: task, callbacks: callbacks);
  }
}
