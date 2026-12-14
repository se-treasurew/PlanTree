import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../providers/workspace_providers.dart';
import 'reparent_task_dialog.dart';
import 'task_action_dialogs.dart';

/// A row often disappears as soon as its period changes. Anchor the optional
/// follow-up to the workspace Scaffold and guard against a workspace switch.
void showDeferredTaskFeedback(
  BuildContext host,
  ProviderContainer scope,
  TaskItem task, {
  required bool touchTarget,
  String? message,
}) {
  final linked = task.parentId != null;
  final result = message ?? '已顺延至 ${task.periodKey}';
  showTaskActionFeedback(
    host,
    linked ? '$result，保留原父任务' : result,
    touchTarget: touchTarget,
    actionLabel: linked ? '改挂' : null,
    onAction: linked
        ? () => chooseDeferredParent(host, scope, task, touchTarget)
        : null,
  );
}

Future<void> chooseDeferredParent(
  BuildContext context,
  ProviderContainer scope,
  TaskItem task,
  bool touchTarget,
) async {
  bool sameScope() =>
      identical(ProviderScope.containerOf(context, listen: false), scope);
  if (!context.mounted || !sameScope()) return;
  try {
    final tasks = await scope.read(allLiveTasksProvider.future);
    if (!context.mounted || !sameScope()) return;
    final choice = await showReparentTaskDialog(
      context,
      task: task,
      allLiveTasks: tasks,
    );
    if (!context.mounted ||
        !sameScope() ||
        choice == null ||
        choice.parentId == task.parentId) {
      return;
    }
    await scope
        .read(taskActionsProvider)
        .reparentTask(
          task.id,
          choice.parentId,
          expectedParentId: task.parentId,
        );
    if (!context.mounted || !sameScope()) return;
    if (choice.parentId case final id?) {
      scope.read(collapsedTreeNodeIdsProvider.notifier).expand(id);
    }
    showTaskActionFeedback(
      context,
      choice.parentId == null ? '已设为独立根节点' : '已更新父任务挂载',
      touchTarget: touchTarget,
    );
  } on Object catch (error) {
    if (!context.mounted || !sameScope()) return;
    showTaskActionFeedback(
      context,
      describeActionError(error),
      isError: true,
      touchTarget: touchTarget,
    );
  }
}
