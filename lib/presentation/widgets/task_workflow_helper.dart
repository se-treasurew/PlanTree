import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/task_repository.dart';
import '../providers/day_view_providers.dart';
import 'period_formatters.dart';
import 'period_picker_dialog.dart';
import 'task_action_dialogs.dart';
import 'task_context_menu.dart';
import 'task_editor_dialog.dart';

/// Shared UI workflow helpers for creating, editing, deferring, copying, and
/// safely deleting tasks with consistent Linear feedback banners.
class TaskWorkflowHelper {
  const TaskWorkflowHelper({
    required this.context,
    required this.ref,
    required this.anchorDate,
    required this.today,
    this.fullScreenEditor = false,
  });

  final BuildContext context;
  final WidgetRef ref;
  final DateTime anchorDate;
  final DateTime today;
  final bool fullScreenEditor;

  TaskActionsController get _actions => ref.read(taskActionsProvider);

  Future<void> runAction(
    Future<void> Function() op, {
    String? successMessage,
    String? actionLabel,
    VoidCallback? onAction,
  }) async {
    try {
      await op();
      if (successMessage != null && context.mounted) {
        showTaskActionFeedback(
          context,
          successMessage,
          touchTarget: fullScreenEditor,
          actionLabel: actionLabel,
          onAction: onAction,
        );
      }
    } catch (error) {
      if (context.mounted) {
        showTaskActionFeedback(
          context,
          describeActionError(error),
          isError: true,
          touchTarget: fullScreenEditor,
        );
      }
    }
  }

  Future<void> scheduleTaskWithUndo(
    TaskItem task,
    int startMinute,
    int endMinute,
  ) {
    final int? prevStart = task.startMinute;
    final int? prevEnd = task.endMinute;
    final int? prevRemind = task.remindOffsetMinutes;
    final String rangeText =
        PeriodFormatters.formatScheduleRange(startMinute, endMinute);
    final String prefix = prevStart == null ? '已排期至' : '已移至';
    return runAction(
      () => _actions.scheduleTask(
        taskId: task.id,
        startMinute: startMinute,
        endMinute: endMinute,
      ),
      successMessage: '$prefix $rangeText',
      actionLabel: '撤销',
      onAction: () {
        if (prevStart != null && prevEnd != null) {
          runAction(
            () => _actions.updateTask(
              UpdateTaskInput(
                taskId: task.id,
                startMinute: prevStart,
                endMinute: prevEnd,
                remindOffsetMinutes: prevRemind,
              ),
            ),
          );
        } else {
          runAction(() => _actions.unscheduleTask(task.id));
        }
      },
    );
  }

  Future<void> unscheduleTaskWithUndo(TaskItem task) {
    final int? prevStart = task.startMinute;
    final int? prevEnd = task.endMinute;
    final int? prevRemind = task.remindOffsetMinutes;
    return runAction(
      () => _actions.unscheduleTask(task.id),
      successMessage: '已取消排期',
      actionLabel: (prevStart != null && prevEnd != null) ? '撤销' : null,
      onAction: (prevStart != null && prevEnd != null)
          ? () => runAction(
                () => _actions.updateTask(
                  UpdateTaskInput(
                    taskId: task.id,
                    startMinute: prevStart,
                    endMinute: prevEnd,
                    remindOffsetMinutes: prevRemind,
                  ),
                ),
              )
          : null,
    );
  }

  Future<void> openCreateDialog({
    Granularity initialGranularity = Granularity.day,
    String? initialPeriodKey,
    String? initialParentId,
    int? initialStartMinute,
    int? initialEndMinute,
  }) async {
    final List<TaskItem> allLive =
        ref.read(allLiveTasksProvider).value ?? const <TaskItem>[];
    final TaskEditorResult? result = await showTaskEditorDialog(
      context,
      anchorDate: anchorDate,
      today: today,
      allLiveTasks: allLive,
      initialGranularity: initialGranularity,
      initialPeriodKey: initialPeriodKey,
      initialParentId: initialParentId,
      initialStartMinute: initialStartMinute,
      initialEndMinute: initialEndMinute,
      fullScreen: fullScreenEditor,
    );
    if (result == null || !context.mounted) {
      return;
    }
    await runAction(
      () => _actions.createTask(
        CreateTaskInput(
          title: result.title,
          note: result.note,
          parentId: result.parentId,
          granularity: result.granularity,
          periodKey: result.periodKey,
          startMinute: result.startMinute,
          endMinute: result.endMinute,
          remindOffsetMinutes: result.remindOffsetMinutes,
        ),
      ),
    );
  }

  Future<void> openEditDialog(TaskItem task) async {
    final List<TaskItem> allLive =
        ref.read(allLiveTasksProvider).value ?? const <TaskItem>[];
    final TaskEditorResult? result = await showTaskEditorDialog(
      context,
      anchorDate: anchorDate,
      today: today,
      allLiveTasks: allLive,
      existingTask: task,
      fullScreen: fullScreenEditor,
    );
    if (result == null || !context.mounted) {
      return;
    }
    final bool titleChanged = result.title != task.title.trim();
    final bool noteChanged = (result.note ?? '') != (task.note?.trim() ?? '');
    final bool parentChanged = result.parentId != task.parentId;
    final bool periodChanged = result.periodKey != task.periodKey;
    final bool scheduleChanged = result.clearedSchedule ||
        result.startMinute != task.startMinute ||
        result.endMinute != task.endMinute ||
        result.remindOffsetMinutes != task.remindOffsetMinutes;
    if (!titleChanged && !noteChanged && !parentChanged && !periodChanged &&
        !scheduleChanged) {
      return;
    }
    // An existing schedule also moves when the user chooses a different day.
    final bool guardSchedule = scheduleChanged ||
        (periodChanged && task.granularity == Granularity.day);
    await runAction(
      () => _actions.updateTask(
        UpdateTaskInput(
          taskId: task.id,
          title: titleChanged ? result.title : null,
          note: noteChanged ? result.note : unsetField,
          parentId: parentChanged ? result.parentId : unsetField,
          periodKey: periodChanged ? result.periodKey : null,
          startMinute: scheduleChanged ? result.startMinute : unsetField,
          endMinute: scheduleChanged ? result.endMinute : unsetField,
          remindOffsetMinutes: scheduleChanged ? result.remindOffsetMinutes : unsetField,
          clearSchedule: result.clearedSchedule,
          expectedSchedule: guardSchedule ? task : null,
          expectedParentId: parentChanged ? task.parentId : unsetField,
        ),
      ),
    );
  }

  Future<void> handleSafeDelete(TaskItem task) async {
    final int childrenCount = await _actions.countDirectLiveChildren(task.id);
    if (!context.mounted) {
      return;
    }
    final bool confirmed = await showSafeDeleteTaskDialog(
      context,
      task: task,
      directLiveChildrenCount: childrenCount,
    );
    if (!confirmed) {
      return;
    }
    await runAction(
      () => _actions.softDeleteTask(task.id),
      successMessage:
          childrenCount > 0 ? '已删除任务并解除 $childrenCount 个子任务挂载' : null,
    );
  }

  Future<void> handleDeferPick(TaskItem task) async {
    final String? target = await showTargetPeriodPickerDialog(
      context,
      granularity: task.granularity,
      initialPeriodKey: task.granularity.shiftPeriodKey(task.periodKey, 1),
      today: today,
      title: '选择顺延目标周期',
      strictlyAfterPeriodKey: task.periodKey,
    );
    if (target == null) {
      return;
    }
    await runAction(() => _actions.deferTask(task.id, target));
  }

  Future<void> handleCopyPick(TaskItem task) async {
    final String? target = await showTargetPeriodPickerDialog(
      context,
      granularity: task.granularity,
      initialPeriodKey: task.granularity.shiftPeriodKey(task.periodKey, 1),
      today: today,
      title: '选择复制目标周期',
    );
    if (target == null) {
      return;
    }
    await runAction(
      () => _actions.copyTaskToPeriod(task.id, target),
      successMessage: '已复制至 $target',
    );
  }

  /// Builds a standard full set of right-click context-menu callbacks for
  /// [task] across Week, Month, Year, and Tree views.
  TaskContextMenuCallbacks buildMenuCallbacks(
    TaskItem task, {
    VoidCallback? onOpenTree,
    VoidCallback? onReparent,
    bool? isSubtreeCollapsed,
    VoidCallback? onToggleSubtree,
  }) {
    final String nextPeriod = task.granularity.shiftPeriodKey(task.periodKey, 1);
    return TaskContextMenuCallbacks(
      isSubtreeCollapsed: isSubtreeCollapsed,
      onToggleSubtree: onToggleSubtree,
      onToggleDone: () => runAction(() => _actions.toggleDone(task)),
      onEdit: () => openEditDialog(task),
      onOpenTree: onOpenTree,
      onReparent: onReparent,
      onUnschedule: task.isScheduled
          ? () => runAction(
                () => _actions.unscheduleTask(task.id),
                successMessage: '已取消排期',
              )
          : null,
      onDeferNext: () =>
          runAction(() => _actions.deferTask(task.id, nextPeriod)),
      onDeferPick: () => handleDeferPick(task),
      onCopyNext: () => runAction(
        () => _actions.copyTaskToPeriod(task.id, nextPeriod),
        successMessage: '已复制至 $nextPeriod',
      ),
      onCopyPick: () => handleCopyPick(task),
      onChangeStatus: (TaskStatus s) =>
          runAction(() => _actions.setStatus(task.id, s)),
      onDelete: () => handleSafeDelete(task),
    );
  }
}
