import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';

/// Unified context-menu actions available across all task cards, rows, pills,
/// timeline blocks, and goal tree nodes.
enum TaskMenuAction {
  toggleSubtree,
  toggleDone,
  edit,
  openTree,
  reparent,
  unschedule,
  deferToday,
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
    this.onDeferToday,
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
  final VoidCallback? onDeferToday;
  final VoidCallback? onDeferNext;
  final VoidCallback? onDeferPick;
  final VoidCallback? onCopyNext;
  final VoidCallback? onCopyPick;
  final ValueChanged<TaskStatus>? onChangeStatus;
  final VoidCallback? onDelete;
}

/// Builds Crisp Light menu entries dynamically based on [task] and [callbacks].
List<PopupMenuEntry<TaskMenuAction>> buildTaskMenuEntries(
  BuildContext context, {
  required TaskItem task,
  required TaskContextMenuCallbacks callbacks,
}) {
  final AppTokens tokens = context.tokens;
  final TextTheme textTheme = Theme.of(context).textTheme;
  final String nextLabel = task.granularity == Granularity.day ? '明天' : '下一周期';
  final List<PopupMenuEntry<TaskMenuAction>> items =
      <PopupMenuEntry<TaskMenuAction>>[];

  PopupMenuItem<TaskMenuAction> entry(
    TaskMenuAction action,
    IconData icon,
    String label, {
    bool danger = false,
  }) {
    final Color fg = danger ? tokens.semanticOverdue : tokens.textPrimary;
    return PopupMenuItem<TaskMenuAction>(
      height: 34,
      value: action,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 15, color: danger ? fg : tokens.textSecondary),
          SizedBox(width: tokens.space2),
          Text(label, style: textTheme.bodyMedium?.copyWith(color: fg)),
        ],
      ),
    );
  }

  if (callbacks.onToggleSubtree != null) {
    final bool collapsed = callbacks.isSubtreeCollapsed ?? false;
    items.add(
      entry(
        TaskMenuAction.toggleSubtree,
        collapsed ? Icons.unfold_more : Icons.unfold_less,
        collapsed ? '展开子树' : '折叠子树',
      ),
    );
  }
  if (callbacks.onToggleDone != null) {
    items.add(
      entry(
        TaskMenuAction.toggleDone,
        task.isDone ? Icons.undo : Icons.check_circle_outline,
        task.isDone ? '恢复为待办' : '标记已完成',
      ),
    );
  }
  if (callbacks.onEdit != null) {
    items.add(entry(TaskMenuAction.edit, Icons.edit_outlined, '编辑任务'));
  }
  if (callbacks.onOpenTree != null) {
    items.add(
      entry(
        TaskMenuAction.openTree,
        Icons.account_tree_outlined,
        '查看关联复盘树',
      ),
    );
  }
  if (callbacks.onReparent != null && task.granularity != Granularity.year) {
    items.add(
      entry(
        TaskMenuAction.reparent,
        Icons.drive_file_move_outlined,
        '重新挂载父任务…',
      ),
    );
  }
  if (callbacks.onUnschedule != null && task.isScheduled) {
    items.add(
      entry(TaskMenuAction.unschedule, Icons.schedule_outlined, '取消排期'),
    );
  }

  final bool hasScheduleOps = callbacks.onDeferToday != null ||
      callbacks.onDeferNext != null ||
      callbacks.onDeferPick != null ||
      callbacks.onCopyNext != null ||
      callbacks.onCopyPick != null;
  if (items.isNotEmpty && hasScheduleOps) {
    items.add(const PopupMenuDivider(height: 1));
  }

  if (callbacks.onDeferToday != null) {
    items.add(entry(TaskMenuAction.deferToday, Icons.today_outlined, '顺延至今天'));
  }
  if (callbacks.onDeferNext != null) {
    items.add(
      entry(
        TaskMenuAction.deferNext,
        Icons.arrow_forward,
        '顺延至$nextLabel',
      ),
    );
  }
  if (callbacks.onDeferPick != null) {
    items.add(
      entry(TaskMenuAction.deferPick, Icons.event_repeat, '顺延至指定周期…'),
    );
  }
  if (callbacks.onCopyNext != null) {
    items.add(
      entry(TaskMenuAction.copyNext, Icons.content_copy, '复制至$nextLabel'),
    );
  }
  if (callbacks.onCopyPick != null) {
    items.add(
      entry(TaskMenuAction.copyPick, Icons.copy_all_outlined, '复制至指定周期…'),
    );
  }

  if (callbacks.onChangeStatus != null || callbacks.onDelete != null) {
    if (items.isNotEmpty) {
      items.add(const PopupMenuDivider(height: 1));
    }
    if (callbacks.onChangeStatus != null) {
      items.add(
        entry(
          TaskMenuAction.toggleCancel,
          task.isCancelled ? Icons.restore : Icons.block_outlined,
          task.isCancelled ? '恢复为待办' : '取消任务',
        ),
      );
    }
    if (callbacks.onDelete != null) {
      items.add(
        entry(
          TaskMenuAction.delete,
          Icons.delete_outline,
          '删除任务',
          danger: true,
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
    case TaskMenuAction.deferToday:
      callbacks.onDeferToday?.call();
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

/// Opens a zero-elevation Crisp Light context menu anchored at [globalPosition].
Future<void> showTaskContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required TaskItem task,
  required TaskContextMenuCallbacks callbacks,
}) async {
  final List<PopupMenuEntry<TaskMenuAction>> entries = buildTaskMenuEntries(
    context,
    task: task,
    callbacks: callbacks,
  );
  if (entries.isEmpty) {
    return;
  }

  final AppTokens tokens = context.tokens;
  final RenderObject? overlayObj =
      Overlay.of(context).context.findRenderObject();
  final Size overlaySize =
      overlayObj is RenderBox ? overlayObj.size : MediaQuery.sizeOf(context);

  final TaskMenuAction? selected = await showMenu<TaskMenuAction>(
    context: context,
    position: RelativeRect.fromLTRB(
      globalPosition.dx,
      globalPosition.dy,
      overlaySize.width - globalPosition.dx,
      overlaySize.height - globalPosition.dy,
    ),
    elevation: 0,
    color: tokens.bgSurface,
    surfaceTintColor: tokens.bgSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(tokens.radiusLg),
      side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
    ),
    items: entries,
  );
  if (selected != null) {
    dispatchTaskMenuAction(selected, task: task, callbacks: callbacks);
  }
}
