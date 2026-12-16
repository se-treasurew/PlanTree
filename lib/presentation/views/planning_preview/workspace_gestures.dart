import 'dart:async';

import 'package:flutter/gestures.dart' show kPrecisePointerPanSlop;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/plan_batch.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_parent.dart';
import '../../../domain/services/planning_drop_service.dart';
import '../../../domain/services/planning_parent_service.dart';
import '../../widgets/threshold_draggable.dart';
import '../tree_review/tree_graph_canvas.dart';
import 'planning_dialog.dart';
import 'planning_editor.dart';
import 'planning_workflow.dart';
import 'preview_controller.dart';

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

  bool _accept(TaskItem source) =>
      !controller.saving &&
      (controller.byTime
          ? _drop.periodFor(controller.data, source, node) != null
          : _drop.parentFor(controller.data, source, node) != null);

  Future<void> _move(BuildContext context, TaskItem source) async {
    final c = controller;
    final data = c.data;
    final byTime = c.byTime;
    if (!_accept(source)) return;
    try {
      final period = byTime ? _drop.periodFor(data, source, node) : null;
      final parent = byTime ? null : _drop.parentFor(data, source, node);
      final cross =
          parent != null &&
          const PlanningParentService().isCrossPeriod(
            data,
            parent,
            source.granularity,
            source.periodKey,
          );
      final message = byTime
          ? '将「${source.title}」从 ${source.periodKey} 改至 $period。归属不变，不增加顺延次数。'
          : '将「${source.title}」移至「${node.title}」。${cross ? '这是跨期关联，上级在 ${node.period}。' : ''}任务和下级的时间保持不变。';
      final ok = await confirmPlanningAction(
        context,
        title: byTime
            ? '调整时间安排'
            : cross
            ? '确认跨期关联'
            : '更换上级',
        message: message,
        confirm: byTime ? '确认改期' : '确认改挂',
      );
      if (!ok || !context.mounted) return;
      if (byTime != c.byTime || !_accept(source)) {
        planningMessage(context, '任务或目标已变化，请重新选择。');
        return;
      }
      if (period != null) {
        await runPlanningBranch(
          context,
          c,
          TaskParent.task(source.id),
          PlanAction.reschedule,
          period: period,
        );
      } else if (parent != null) {
        await c.saveLocal((repo) async {
          await repo.reparent(source, parent);
          return 'task:${source.id}';
        }, showGoal: true);
      }
    } catch (e) {
      if (context.mounted) planningMessage(context, planningError(e));
    }
  }

  Widget _drag(BuildContext context, TaskItem task, Widget card) {
    final t = context.tokens;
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
        data: task,
        maxSimultaneousDrags: 1,
        rootOverlay: true,
        delay: const Duration(milliseconds: 300),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: feedback,
        child: card,
      );
    }
    return ThresholdDraggable<TaskItem>(
      data: task,
      maxSimultaneousDrags: 1,
      rootOverlay: true,
      // Match the enclosing canvas. With a larger threshold a slow mouse
      // move starts panning before the node can claim this gesture.
      dragSlop: kPrecisePointerPanSlop,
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
      onSecondaryTapUp: (_) => onOpen(),
      child: child,
    );
    if (node.record != null || node.kind == DisplayKind.archive) return card;
    final active = source != null && (!controller.byTime || source.isTodo)
        ? _drag(context, source, card)
        : card;
    return DragTarget<TaskItem>(
      onWillAcceptWithDetails: (d) => _accept(d.data),
      onAcceptWithDetails: (d) => unawaited(_move(context, d.data)),
      builder: (_, incoming, _) => DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: incoming.isEmpty
              ? null
              : Border.all(color: t.accentPrimary, width: 2 * t.borderWidth),
          borderRadius: BorderRadius.circular(t.radiusMd),
        ),
        child: active,
      ),
    );
  }
}
