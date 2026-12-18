import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/granularity.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/account_sync_controller.dart';
import '../../domain/repositories/task_repository.dart';
import '../providers/account_sync_providers.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import 'deferred_task_feedback.dart';
import 'period_formatters.dart';
import 'period_picker_dialog.dart';
import 'schedule_overlap_dialog.dart';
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

  String? get _taskColorUnavailableReason {
    final AccountSyncState? account = ref.read(accountSyncControllerProvider)?.state;
    if (account?.taskColorsAvailable ?? true) return null;
    return account?.taskColorsSupported == false
        ? '升级同步服务后可编辑任务色标。'
        : '连接服务器确认色标支持后可编辑。';
  }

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

  Future<TaskItem?> _commitScheduleAction(
    Future<TaskItem> Function(ScheduleOverlapApproval?) op, {
    BuildContext? confirmContext,
    String? successMessage,
    ValueChanged<TaskItem>? onUndo,
  }) async {
    final BuildContext promptContext = confirmContext ?? context;
    ScheduleOverlapApproval? approval;
    try {
      while (context.mounted && promptContext.mounted) {
        try {
          final TaskItem committed = await op(approval);
          if (successMessage != null && context.mounted) {
            showTaskActionFeedback(
              context,
              successMessage,
              touchTarget: fullScreenEditor,
              actionLabel: onUndo == null ? null : '撤销',
              onAction: onUndo == null ? null : () => onUndo(committed),
            );
          }
          return committed;
        } on ScheduleOverlapException catch (overlap) {
          if (!promptContext.mounted) return null;
          final bool proceed = await showScheduleOverlapDialog(
            promptContext,
            periodKey: overlap.periodKey,
            startMinute: overlap.startMinute,
            endMinute: overlap.endMinute,
            conflicts: <ScheduleOverlapEntry>[
              for (final TaskItem task in overlap.conflicts)
                (
                  title: task.title,
                  startMinute: task.startMinute!,
                  endMinute: task.endMinute!,
                ),
            ],
            touchTarget: fullScreenEditor,
          );
          if (!proceed) return null;
          approval = overlap.approval;
        }
      }
    } on Object catch (error) {
      if (context.mounted) {
        showTaskActionFeedback(
          context,
          describeActionError(error),
          isError: true,
          touchTarget: fullScreenEditor,
        );
      }
    }
    return null;
  }

  Future<bool> scheduleTaskWithUndo(
    TaskItem task,
    int startMinute,
    int endMinute, {
    Object? reminder = unsetField,
    BuildContext? confirmContext,
  }) async {
    final String rangeText = PeriodFormatters.formatScheduleRange(
      startMinute,
      endMinute,
    );
    final String prefix = task.isScheduled ? '已移至' : '已排期至';
    final TaskItem? committed = await _commitScheduleAction(
      (approval) => _actions.updateTask(
        UpdateTaskInput(
          taskId: task.id,
          startMinute: startMinute,
          endMinute: endMinute,
          remindOffsetMinutes: reminder,
          expectedSchedule: task,
        ),
        overlapApproval: approval,
      ),
      confirmContext: confirmContext,
      successMessage: '$prefix $rangeText',
      onUndo: (TaskItem saved) => _undoSchedule(task, saved),
    );
    return committed != null;
  }

  Future<void> unscheduleTaskWithUndo(TaskItem task) async {
    await _commitScheduleAction(
      (approval) => _actions.updateTask(
        UpdateTaskInput(
          taskId: task.id,
          clearSchedule: true,
          expectedSchedule: task,
        ),
        overlapApproval: approval,
      ),
      successMessage: '已取消排期',
      onUndo: task.isScheduled ? (saved) => _undoSchedule(task, saved) : null,
    );
  }

  Future<void> _undoSchedule(TaskItem original, TaskItem committed) async {
    await _commitScheduleAction(
      (approval) => _actions.updateTask(
        UpdateTaskInput(
          taskId: original.id,
          startMinute: original.startMinute,
          endMinute: original.endMinute,
          remindOffsetMinutes: original.remindOffsetMinutes,
          clearSchedule: !original.isScheduled,
          expectedSchedule: committed,
        ),
        overlapApproval: approval,
      ),
    );
  }

  Future<TaskItem?> openCreateDialog({
    Granularity initialGranularity = Granularity.day,
    String? initialPeriodKey,
    String? initialParentId,
    int? initialStartMinute,
    int? initialEndMinute,
  }) async {
    final List<TaskItem> allLive =
        ref.read(allLiveTasksProvider).value ?? const <TaskItem>[];
    TaskItem? created;
    await showTaskEditorDialog(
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
      taskColorUnavailableReason: _taskColorUnavailableReason,
      onSave: (BuildContext editorContext, TaskEditorResult result) async {
        final CreateTaskInput input = CreateTaskInput(
          title: result.title,
          note: result.note,
          parentId: result.parentId,
          granularity: result.granularity,
          periodKey: result.periodKey,
          startMinute: result.startMinute,
          endMinute: result.endMinute,
          remindOffsetMinutes: result.remindOffsetMinutes,
          color: result.color,
        );
        created = await _commitScheduleAction(
          (approval) => _actions.createTask(input, overlapApproval: approval),
          confirmContext: editorContext,
        );
        return created != null;
      },
    );
    return created;
  }

  Future<void> openEditDialog(TaskItem task) async {
    final List<TaskItem> allLive =
        ref.read(allLiveTasksProvider).value ?? const <TaskItem>[];
    await showTaskEditorDialog(
      context,
      anchorDate: anchorDate,
      today: today,
      allLiveTasks: allLive,
      existingTask: task,
      fullScreen: fullScreenEditor,
      taskColorUnavailableReason: _taskColorUnavailableReason,
      onSave: (BuildContext editorContext, TaskEditorResult result) =>
          _saveEdit(editorContext, task, result),
    );
  }

  Future<bool> _saveEdit(
    BuildContext editorContext,
    TaskItem task,
    TaskEditorResult result,
  ) async {
    final bool titleChanged = result.title != task.title.trim();
    final bool noteChanged = (result.note ?? '') != (task.note?.trim() ?? '');
    final bool parentChanged = result.parentId != task.parentId;
    final bool periodChanged = result.periodKey != task.periodKey;
    final bool colorChanged = result.color != task.color;
    final bool scheduleChanged =
        result.clearedSchedule ||
        result.startMinute != task.startMinute ||
        result.endMinute != task.endMinute ||
        result.remindOffsetMinutes != task.remindOffsetMinutes;
    if (!titleChanged &&
        !noteChanged &&
        !parentChanged &&
        !periodChanged &&
        !colorChanged &&
        !scheduleChanged) {
      return true;
    }
    // An existing schedule also moves when the user chooses a different day.
    final bool guardSchedule =
        scheduleChanged ||
        (periodChanged && task.granularity == Granularity.day);
    final UpdateTaskInput input = UpdateTaskInput(
      taskId: task.id,
      title: titleChanged ? result.title : null,
      note: noteChanged ? result.note : unsetField,
      parentId: parentChanged ? result.parentId : unsetField,
      periodKey: periodChanged ? result.periodKey : null,
      startMinute: scheduleChanged ? result.startMinute : unsetField,
      endMinute: scheduleChanged ? result.endMinute : unsetField,
      remindOffsetMinutes: scheduleChanged
          ? result.remindOffsetMinutes
          : unsetField,
      clearSchedule: result.clearedSchedule,
      color: colorChanged ? result.color : unsetField,
      expectedSchedule: guardSchedule ? task : null,
      expectedParent: parentChanged ? task.parent : null,
    );
    return await _commitScheduleAction(
          (approval) => _actions.updateTask(input, overlapApproval: approval),
          confirmContext: editorContext,
        ) !=
        null;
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
      successMessage: childrenCount > 0
          ? '已删除任务并解除 $childrenCount 个子任务挂载'
          : null,
    );
  }

  Future<void> handleDeferPick(TaskItem task) async {
    final suggested = ref.read(taskLifecycleServiceProvider)
        .suggestedDeferTarget(task, today);
    final String? target = await showTargetPeriodPickerDialog(
      context,
      granularity: task.granularity,
      initialPeriodKey: suggested,
      today: today,
      title: '选择顺延目标周期',
      strictlyAfterPeriodKey: task.periodKey,
    );
    if (target == null || !context.mounted) {
      return;
    }
    await deferTask(task, target);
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
    await copyTask(task, target);
  }

  Future<void> deferTask(
    TaskItem task,
    String target, {
    String? successMessage,
  }) async {
    final host = Scaffold.maybeOf(context)?.context ?? context;
    final scope = ProviderScope.containerOf(context, listen: false);
    final committed = await _commitScheduleAction(
      (approval) =>
          _actions.deferTask(task.id, target, overlapApproval: approval),
    );
    if (committed == null || !host.mounted) return;
    showDeferredTaskFeedback(
      host, scope, committed,
      touchTarget: fullScreenEditor, message: successMessage,
    );
  }

  Future<void> copyTask(TaskItem task, String target) async {
    await _commitScheduleAction(
      (approval) =>
          _actions.copyTaskToPeriod(task.id, target, overlapApproval: approval),
      successMessage: '已复制至 $target',
    );
  }

  Future<void> toggleDone(TaskItem task) =>
      changeStatus(task, task.isDone ? TaskStatus.todo : TaskStatus.done);

  Future<void> changeStatus(
    TaskItem task,
    TaskStatus status, {
    String? successMessage,
  }) async {
    await _commitScheduleAction(
      (approval) =>
          _actions.setStatus(task.id, status, overlapApproval: approval),
      successMessage: successMessage,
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
    final String nextPeriod = task.granularity.shiftPeriodKey(
      task.periodKey,
      1,
    );
    final current = task.granularity.periodKeyForDate(today);
    final overdue = ref.read(taskLifecycleServiceProvider).isOverdue(task, today);
    return TaskContextMenuCallbacks(
      currentPeriodKey: current,
      isSubtreeCollapsed: isSubtreeCollapsed,
      onToggleSubtree: onToggleSubtree,
      onToggleDone: () => toggleDone(task),
      onEdit: () => openEditDialog(task),
      onOpenTree: onOpenTree,
      onReparent: onReparent ?? (task.deferCount > 0
          ? () => chooseDeferredParent(
                context, ProviderScope.containerOf(context, listen: false),
                task, fullScreenEditor,
              )
          : null),
      onUnschedule: task.isScheduled
          ? () => runAction(
              () => _actions.unscheduleTask(task.id),
              successMessage: '已取消排期',
            )
          : null,
      onDeferCurrent: overdue ? () => deferTask(task, current) : null,
      onDeferNext: current == nextPeriod ? null : () => deferTask(task, nextPeriod),
      onDeferPick: () => handleDeferPick(task),
      onCopyNext: () => copyTask(task, nextPeriod),
      onCopyPick: () => handleCopyPick(task),
      onChangeStatus: (TaskStatus s) => changeStatus(task, s),
      onDelete: () => handleSafeDelete(task),
    );
  }
}
