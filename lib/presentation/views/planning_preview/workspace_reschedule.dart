import 'package:material_ui/material_ui.dart';

import '../../../domain/models/plan_batch.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/services/planning_drop_service.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_dialog.dart';
import 'planning_workflow.dart';
import 'preview_controller.dart';

/// Both visible nodes and the temporary date bar use the regular plan workflow.
/// The picker and confirmation are outside the transaction, so recheck before
/// showing the confirmation and again before applying the change.
Future<void> rescheduleByDrop(
  BuildContext context,
  WorkspaceTreeController c,
  TaskItem task, {
  TreeDisplayNode? node,
  TimeDropShortcut? shortcut,
}) async {
  assert((node == null) != (shortcut == null));
  if (!c.byTime || c.saving || c.editor.dragCancelled) return;
  try {
    var period = node?.period ?? shortcut?.period;
    if (shortcut != null && period == null) {
      period = await showTargetPeriodPickerDialog(
        context,
        title: '改期 · ${shortcut.label}',
        granularity: task.granularity,
        initialPeriodKey: task.periodKey,
        today: c.data.today,
      );
      if (period == null || !context.mounted) return;
    }
    bool valid() {
      if (!c.byTime || c.saving) return false;
      final reason = const PlanningDropService().rejection(
        c.data,
        task,
        period,
        node: node,
      );
      if (reason != null) planningMessage(context, reason);
      return reason == null;
    }

    if (!valid()) return;
    final ok = await confirmPlanningAction(
      context,
      title: '调整时间安排',
      message: '将「${task.title}」从 ${task.periodKey} 改至 $period。归属不变，不增加顺延次数。',
      confirm: '确认改期',
    );
    if (!ok || !context.mounted || !valid()) return;
    await runPlanningBranch(
      context,
      c,
      TaskParent.task(task.id),
      PlanAction.reschedule,
      period: period,
    );
  } catch (e) {
    if (context.mounted) planningMessage(context, planningError(e));
  }
}
