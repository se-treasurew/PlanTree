import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../widgets/instant_context_menu.dart';
import '../widgets/task_context_menu.dart';
import '../widgets/task_workflow_helper.dart';

/// Shared bottom-sheet action container for mobile task rows and tree nodes.
Future<void> showMobileTaskActions({
  required BuildContext context,
  required TaskItem task,
  required TaskWorkflowHelper workflow,
  VoidCallback? onOpenRelations,
  VoidCallback? onReparent,
  ValueChanged<TaskItem>? onSchedule,
  ValueChanged<TaskItem>? onUnschedule,
}) async {
  final AppTokens tokens = context.tokens;
  final TaskContextMenuCallbacks callbacks = workflow.buildMenuCallbacks(
    task,
    onOpenTree: onOpenRelations,
    onReparent: onReparent,
  );
  final entries = buildTaskMenuEntries(task: task, callbacks: callbacks);
  void dispatch(TaskMenuAction action) {
    if (action == TaskMenuAction.unschedule && onUnschedule != null) {
      onUnschedule(task);
    } else {
      dispatchTaskMenuAction(action, task: task, callbacks: callbacks);
    }
  }

  final VoidCallback? action = await showModalBottomSheet<VoidCallback>(
    context: context,
    backgroundColor: tokens.bgSurface,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.radiusLg),
      ),
      side: BorderSide(width: tokens.borderWidth, color: tokens.borderSubtle),
    ),
    builder: (BuildContext sheetContext) => SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.symmetric(vertical: tokens.space2),
        children: <Widget>[
          if (onSchedule != null &&
              task.granularity == Granularity.day &&
              !task.isScheduled)
            ListTile(
              leading: const Icon(Icons.schedule_outlined),
              title: const Text('安排时间'),
              textColor: tokens.textPrimary,
              iconColor: tokens.textSecondary,
              onTap: () => Navigator.pop(sheetContext, () => onSchedule(task)),
            ),
          for (final InstantMenuEntry<TaskMenuAction> entry in entries)
            switch (entry) {
              InstantMenuActionItem<TaskMenuAction>() => ListTile(
                leading: Icon(entry.icon),
                title: Text(
                  entry.value == TaskMenuAction.reparent
                      ? '更换父任务'
                      : entry.label,
                ),
                textColor: entry.isDanger
                    ? tokens.semanticOverdue
                    : tokens.textPrimary,
                iconColor: entry.isDanger
                    ? tokens.semanticOverdue
                    : tokens.textSecondary,
                onTap: () =>
                    Navigator.pop(sheetContext, () => dispatch(entry.value)),
              ),
              InstantMenuDivider<TaskMenuAction>() => Divider(
                color: tokens.borderSubtle,
                thickness: tokens.borderWidth,
              ),
            },
        ],
      ),
    ),
  );
  if (action != null && context.mounted) action();
}
