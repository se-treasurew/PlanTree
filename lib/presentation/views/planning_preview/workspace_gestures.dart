import 'dart:async';

import 'package:flutter/gestures.dart' show kPrecisePointerPanSlop;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/planning_drop_service.dart';
import '../../../domain/services/planning_parent_service.dart';
import '../../widgets/threshold_draggable.dart';
import '../tree_review/tree_graph_canvas.dart';
import 'planning_dialog.dart';
import 'planning_editor.dart';
import 'preview_controller.dart';
import 'workspace_commands.dart';
import 'workspace_reschedule.dart';

void openWorkspaceNode(
  BuildContext context,
  WorkspaceTreeController c,
  TreeDisplayNode node,
  VoidCallback open,
) {
  final keys = HardwareKeyboard.instance;
  final editor = c.editor;
  if (editor.multi || keys.isControlPressed || keys.isShiftPressed) {
    if (node.task case final task?) {
      editor.pick(task.id, range: keys.isShiftPressed);
    } else {
      planningMessage(context, '多选只适用于当前任务。');
    }
    return;
  }
  if (Theme.of(context).platform != TargetPlatform.android &&
      (node.task != null || node.goal != null) &&
      editor.doubleClick(node.nodeId)) {
    editor.rename(node);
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
          await openPlanningEditor(context, c, initialScale: scale);
        }
      },
      child: child,
    );
  }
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

  Future<void> _move(BuildContext context, TaskItem source) async {
    final c = controller;
    if (c.saving || c.editor.dragCancelled) return;
    if (c.byTime) {
      await rescheduleByDrop(context, c, source, node: node);
      return;
    }
    final parent = _drop.parentFor(c.data, source, node);
    if (parent == null) return;
    try {
      final edit = PlanningEdit.move(c.data, [source.id], parent);
      final cross = const PlanningParentService().isCrossPeriod(
        c.data,
        parent,
        source.granularity,
        source.periodKey,
      );
      final ok = await confirmPlanningAction(
        context,
        title: cross ? '确认跨期关联' : '更换上级',
        message:
            '将「${source.title}」移至「${node.title}」。${cross ? '这是跨期关联，上级在 ${node.period}。' : ''}任务和下级的时间保持不变。',
        confirm: '确认改挂',
      );
      if (!ok || !context.mounted) return;
      if (c.byTime ||
          c.saving ||
          _drop.parentFor(c.data, source, node) != parent) {
        planningMessage(context, '任务或目标已变化，请重新选择。');
        return;
      }
      await c.editor.execute(edit, showGoal: true);
    } catch (e) {
      if (context.mounted) planningMessage(context, planningError(e));
    }
  }

  Widget _drag(BuildContext context, TaskItem task, Widget card) {
    final t = context.tokens;
    final time = controller.byTime;
    void start() {
      controller.editor.dragCancelled = false;
      if (time) controller.draggingTime.value = task;
    }

    void finish() => controller.endTimeDrag(task);
    void cancel(Velocity _, Offset _) {
      finish();
      if (time &&
          context.mounted &&
          controller.byTime &&
          !controller.editor.dragCancelled) {
        planningMessage(context, '未改期。请拖到顶部改期栏或高亮的时间节点。');
      }
    }

    final feedback = FractionalTranslation(
      translation: const Offset(-.5, -1.15),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 212),
        padding: EdgeInsets.symmetric(horizontal: t.space3, vertical: t.space2),
        decoration: BoxDecoration(
          color: t.bgSelected,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(color: t.accentPrimary, width: t.borderWidth),
        ),
        child: Text(
          '${controller.byTime ? '改期' : '改挂'} · ${task.title}',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: t.accentPrimary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
    if (Theme.of(context).platform == TargetPlatform.android) {
      return LongPressDraggable<TaskItem>(
        key: ValueKey(task.id),
        data: task,
        maxSimultaneousDrags: 1,
        rootOverlay: true,
        delay: const Duration(milliseconds: 300),
        onDragStarted: start,
        onDragCompleted: finish,
        onDraggableCanceled: cancel,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: feedback,
        child: card,
      );
    }
    return ThresholdDraggable<TaskItem>(
      key: ValueKey(task.id),
      data: task,
      maxSimultaneousDrags: 1,
      rootOverlay: true,
      // Match the enclosing canvas. With a larger threshold a slow mouse
      // move starts panning before the node can claim this gesture.
      dragSlop: kPrecisePointerPanSlop,
      onDragStarted: start,
      onDragCompleted: finish,
      onDraggableCanceled: cancel,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: feedback,
      child: card,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final source = node.task;
    final card = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) =>
          nodeMenu(context, controller, node, details.globalPosition, onOpen),
      onLongPress: controller.byTime && node.record != null ? onOpen : null,
      child: child,
    );
    if (controller.editor.multi) return child;
    if (node.kind == DisplayKind.archive) return card;
    final active = source != null && (!controller.byTime || source.isTodo)
        ? _drag(context, source, card)
        : card;
    return DragTarget<TaskItem>(
      // Receive invalid time drops as well, to explain why nothing moved.
      onWillAcceptWithDetails: (d) =>
          !controller.saving &&
          (controller.byTime ||
              _drop.parentFor(controller.data, d.data, node) != null),
      onAcceptWithDetails: (d) => unawaited(_move(context, d.data)),
      builder: (_, incoming, _) => ValueListenableBuilder<TaskItem?>(
        valueListenable: controller.draggingTime,
        child: active,
        builder: (_, dragging, child) {
          final over = incoming.isNotEmpty;
          final valid =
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
      ),
    );
  }
}
