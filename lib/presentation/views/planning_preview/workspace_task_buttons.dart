import 'package:material_ui/material_ui.dart';

import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_status.dart';
import '../../widgets/linear_surface_button.dart';
import 'preview_controller.dart';

/// Task-only accounts share the calendar's operations and confirmation UI.
/// Use the host workflow even after closing the mobile details sheet.
List<Widget> taskButtons(
  WorkspaceTreeController controller,
  TreeDisplayNode node,
  bool sheet,
  void Function(VoidCallback) go,
  ValueChanged<TreeDisplayNode?> onCreate,
) {
  final task = node.task;
  final workflow = controller.calendarTasks;
  if (task == null || workflow == null) return const [];
  Widget command(String label, VoidCallback action, {bool danger = false}) =>
      LinearSurfaceButton(
        label: label,
        touchTarget: sheet,
        isDanger: danger,
        onTap: () => go(action),
      );
  return [
    command('编辑', () => workflow.openEditDialog(task)),
    command(
      task.isTodo ? '标记完成' : '恢复待办',
      () => workflow.changeStatus(
        task,
        task.isTodo ? TaskStatus.done : TaskStatus.todo,
      ),
    ),
    if (task.granularity != Granularity.day)
      command('添加下级任务', () => onCreate(node)),
    if (task.isTodo) ...[
      command('顺延', () => workflow.handleDeferPick(task)),
      command('取消任务', () => workflow.changeStatus(task, TaskStatus.cancelled)),
    ],
    command('复制到…', () => workflow.handleCopyPick(task)),
    command('删除', () => workflow.handleSafeDelete(task), danger: true),
  ];
}
