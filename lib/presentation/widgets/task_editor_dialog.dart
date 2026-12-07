import 'package:material_ui/material_ui.dart';

import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import 'task_editor_fields.dart';
import 'task_editor_form.dart';

export 'task_editor_fields.dart' show TaskEditorResult;

/// Shared Create / Edit dialog supporting all 4 granularities in Create mode
/// and enforcing immutable granularity in Edit mode.
Future<TaskEditorResult?> showTaskEditorDialog(
  BuildContext context, {
  required DateTime anchorDate,
  required DateTime today,
  required List<TaskItem> allLiveTasks,
  TaskItem? existingTask,
  Granularity initialGranularity = Granularity.day,
  String? initialPeriodKey,
  String? initialParentId,
  int? initialStartMinute,
  int? initialEndMinute,
  bool fullScreen = false,
  String? taskColorUnavailableReason,
  Future<bool> Function(BuildContext, TaskEditorResult)? onSave,
}) {
  final Widget editor = TaskEditorForm(
    fullScreen: fullScreen,
    anchorDate: anchorDate,
    today: today,
    allLiveTasks: allLiveTasks,
    existingTask: existingTask,
    initialGranularity: existingTask?.granularity ?? initialGranularity,
    initialPeriodKey:
        existingTask?.periodKey ??
        initialPeriodKey ??
        initialGranularity.periodKeyForDate(anchorDate),
    initialParentId: existingTask?.parentId ?? initialParentId,
    initialStartMinute: existingTask?.startMinute ?? initialStartMinute,
    initialEndMinute: existingTask?.endMinute ?? initialEndMinute,
    taskColorUnavailableReason: taskColorUnavailableReason,
    onSave: onSave,
  );
  if (fullScreen) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<TaskEditorResult>(
        fullscreenDialog: true,
        builder: (_) => editor,
      ),
    );
  }
  return showDialog<TaskEditorResult>(context: context, builder: (_) => editor);
}
