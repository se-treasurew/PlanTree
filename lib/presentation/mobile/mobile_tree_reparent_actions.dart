import 'dart:async';

import '../../domain/models/task_item.dart';
import '../../domain/repositories/task_repository.dart';
import '../providers/day_view_providers.dart';
import '../widgets/reparent_task_dialog.dart';
import '../widgets/task_workflow_helper.dart';

class MobileTreeReparentActions {
  const MobileTreeReparentActions(this._workflow, {required this.onMoved});

  final TaskWorkflowHelper _workflow;
  final void Function(TaskItem) onMoved;

  Future<void> chooseParent(TaskItem task) async {
    final Map<String, TaskItem> tasks = _workflow.ref.read(
      liveTasksByIdProvider,
    );
    final ReparentChoice? choice = await showReparentTaskDialog(
      _workflow.context,
      task: task,
      allLiveTasks: tasks.values.toList(growable: false),
    );
    if (choice == null || !_workflow.context.mounted) return;
    final String? parentId = choice.parentId;
    await move(task, parentId == null ? null : tasks[parentId]!);
  }

  Future<void> move(TaskItem task, TaskItem? parent) async {
    final String? parentId = parent?.id;
    if (parentId == task.parentId) return;
    final TaskActionsController actions = _workflow.ref.read(
      taskActionsProvider,
    );

    Future<void> writeParent(String? from, String? to) async {
      final TaskItem saved = await actions.updateTask(
        UpdateTaskInput(taskId: task.id, expectedParentId: from, parentId: to),
      );
      if (_workflow.context.mounted) onMoved(saved);
    }

    await _workflow.runAction(
      () => writeParent(task.parentId, parentId),
      successMessage: parent == null
          ? '已将「${task.title}」设为独立根节点'
          : '已将「${task.title}」挂载至「${parent.title}」',
      actionLabel: '撤销',
      onAction: () {
        if (!_workflow.context.mounted) return;
        unawaited(
          _workflow.runAction(
            () => writeParent(parentId, task.parentId),
            successMessage: '已撤销挂载调整',
          ),
        );
      },
    );
  }
}
