import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/planning_drop_service.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';
import 'workspace_commands.dart';
import 'workspace_create_menu.dart';
import 'workspace_edit_workflow.dart';
import 'workspace_reschedule.dart';
import 'workspace_task_drag.dart';

void openWorkspaceNode(
  BuildContext context,
  WorkspaceTreeController c,
  TreeDisplayNode node,
  VoidCallback open,
) {
  final keys = HardwareKeyboard.instance;
  final editor = c.editor;
  if (editor.suppressCardTap) return;
  if (!c.tasksOnly &&
      (editor.multi || keys.isControlPressed || keys.isShiftPressed)) {
    if (editor.accepts(node)) {
      editor.pick(node, range: keys.isShiftPressed);
    } else {
      planningMessage(context, '多选只适用于当前任务。');
    }
    return;
  }
  if (Theme.of(context).platform != TargetPlatform.android &&
      (node.task != null || node.goal != null) &&
      editor.doubleClick(node.nodeId)) {
    if (c.calendarTasks case final workflow?) {
      if (node.task case final task?) unawaited(workflow.openEditDialog(task));
    } else {
      editor.rename(node);
    }
    return;
  }
  open();
}

class WorkspaceCanvasArea extends StatelessWidget {
  const WorkspaceCanvasArea({
    super.key,
    required this.controller,
    required this.child,
  });
  final PreviewController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c is! WorkspaceTreeController || !c.graph) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) async {
        if (c.editor.multi) return;
        final scale = await showTreeCreateMenu(context, details.globalPosition);
        if (scale != null && context.mounted) {
          await createWorkspaceTask(context, c, initialScale: scale);
        }
      },
      child: child,
    );
  }
}

Future<void> dropWorkspaceTask(
  BuildContext context,
  WorkspaceTreeController c,
  TaskItem source,
  TreeDisplayNode node,
) async {
  if (c.saving || c.editor.dragCancelled) return;
  if (c.byTime) {
    await rescheduleByDrop(context, c, source, node: node);
    return;
  }
  await confirmGoalDrop(context, c, source, node);
}

/// Drag in screen coordinates so targets and feedback work at any zoom.
/// Touch reserves an ordinary swipe for panning the canvas or scrolling a list.
class WorkspaceGestures extends StatelessWidget {
  const WorkspaceGestures({
    super.key,
    required this.controller,
    required this.node,
    required this.onOpen,
    required this.child,
  });

  final WorkspaceTreeController controller;
  final TreeDisplayNode node;
  final VoidCallback onOpen;
  final Widget child;
  static const _drop = PlanningDropService();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final source = node.task;
    final card = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) =>
          nodeMenu(context, controller, node, details.globalPosition, onOpen),
      onLongPress:
          !controller.layout.active && controller.byTime && node.record != null
          ? onOpen
          : null,
      child: child,
    );
    if (controller.editor.multi) return child;
    if (controller.tasksOnly ||
        node.kind == DisplayKind.archive ||
        controller.layout.active ||
        (controller.graph && !controller.layout.ready)) {
      return card;
    }
    final active =
        source != null &&
            (!controller.byTime ||
                (source.isTodo && !controller.layers.contextOnly(node)))
        ? WorkspaceTaskDrag(
            key: ValueKey(source.id),
            controller: controller,
            sourceAt: (_) => source,
            child: card,
          )
        : card;
    Widget framed(bool over) => ValueListenableBuilder<TaskItem?>(
      valueListenable: controller.draggingTask,
      child: active,
      builder: (_, dragging, child) {
        final valid =
            controller.byTime &&
            dragging != null &&
            _drop.periodFor(controller.data, dragging, node) != null;
        final show = over || valid;
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: !show
                ? null
                : Border.all(
                    color: over && controller.byTime && !valid
                        ? t.semanticOverdue
                        : t.accentPrimary,
                    width: (over ? 3 : 1) * t.borderWidth,
                  ),
            borderRadius: BorderRadius.circular(t.radiusMd),
          ),
          child: child,
        );
      },
    );

    // The graph uses one persistent viewport target, including empty space.
    if (controller.graph) return controller.byTime ? framed(false) : active;
    return DragTarget<WorkspaceDragData>(
      // Receive invalid time drops as well, to explain why nothing moved.
      onWillAcceptWithDetails: (d) {
        final task = d.data.task;
        return task != null &&
            d.data.matches(controller) &&
            !controller.saving &&
            (controller.byTime ||
                _drop.parentFor(controller.data, task, node) != null);
      },
      onAcceptWithDetails: (d) {
        if (d.data.task case final task?) {
          unawaited(dropWorkspaceTask(context, controller, task, node));
        }
      },
      builder: (_, incoming, _) => framed(incoming.isNotEmpty),
    );
  }
}
