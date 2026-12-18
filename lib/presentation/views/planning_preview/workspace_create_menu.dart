import 'package:material_ui/material_ui.dart';

import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/instant_context_menu.dart';
import 'planning_editor.dart';
import 'planning_period_field.dart';
import 'preview_controller.dart';

/// The toolbar, empty state, context menu and keyboard use the same entry.
/// Task-only accounts use the calendar editor with the selected tree period.
Future<void> createWorkspaceTask(
  BuildContext context,
  PreviewController controller, {
  TreeDisplayNode? parent,
  TaskItem? sibling,
  Granularity? initialScale,
}) async {
  if (controller.saving) return;
  if (controller case WorkspaceTreeController(calendarTasks: final workflow?)) {
    final ancestor = parent?.task;
    final period = parent?.kind == DisplayKind.period ? parent : null;
    final scale =
        sibling?.granularity ??
        period?.scale ??
        initialScale ??
        (ancestor == null
            ? Granularity.day
            : planningScales(ancestor).firstOrNull);
    if (scale == null) return;
    final created = await workflow.openCreateDialog(
      initialGranularity: scale,
      initialPeriodKey:
          sibling?.periodKey ??
          period?.period ??
          initialPeriod(controller, scale, ancestor),
      initialParentId: sibling?.parentId ?? ancestor?.id,
    );
    if (created != null) controller.revealCreatedTask(created.id);
    return;
  }
  await openPlanningEditor(
    context,
    controller,
    parent: parent,
    sibling: sibling,
    initialScale: initialScale,
  );
}

Future<Granularity?> showTreeCreateMenu(
  BuildContext context,
  Offset position,
) => showInstantContextMenu<Granularity>(
  context: context,
  globalPosition: position,
  entries: const [
    InstantMenuActionItem(
      value: Granularity.year,
      icon: Icons.grid_view_outlined,
      label: '新建年任务',
    ),
    InstantMenuActionItem(
      value: Granularity.month,
      icon: Icons.calendar_month_outlined,
      label: '新建月任务',
    ),
    InstantMenuActionItem(
      value: Granularity.week,
      icon: Icons.view_week_outlined,
      label: '新建周任务',
    ),
    InstantMenuActionItem(
      value: Granularity.day,
      icon: Icons.today_outlined,
      label: '新建日任务',
    ),
  ],
);
