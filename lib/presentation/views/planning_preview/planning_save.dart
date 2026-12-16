import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_color.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/repositories/task_repository.dart';
import 'preview_controller.dart';

extension PlanningSave on PreviewController {
  Future<void> saveEntry({
    required bool goal,
    required TreeDisplayNode? editing,
    required String title,
    required String? note,
    required TaskColor? color,
    required Granularity scale,
    required String period,
    required TaskParent parent,
  }) {
    final controller = this;
    if (controller is WorkspaceTreeController && editing != null) {
      return controller.editor.editContent(editing, (
        title: title,
        note: note,
        color: color,
      ));
    }
    return saveLocal((repo) async {
      if (goal) {
        final saved = await repo.saveGoal(
          previous: editing?.goal,
          title: title,
          note: note,
          color: color,
        );
        return 'goal:${saved.id}';
      }
      if (editing?.task case final task?) {
        await repo.editTask(task, title: title, note: note, color: color);
        return editing!.nodeId;
      }
      final saved = await repo.createTask(
        CreateTaskInput(
          title: title,
          note: note,
          color: color,
          granularity: scale,
          periodKey: period,
          parentId: parent.taskId,
          goalId: parent.goalId,
        ),
      );
      return 'task:${saved.id}';
    }, showGoal: goal);
  }
}
