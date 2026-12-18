import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/planning_drop_service.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';
import 'workspace_edge_pan.dart';
import 'workspace_gestures.dart';
import 'workspace_task_drag.dart';

/// A stationary pointer receives no new DragTarget events while the camera
/// moves. Keep the target in viewport space, and resolve the card afresh for
/// each highlight and again on release, even if the source was culled.
class WorkspaceDropSurface extends StatefulWidget {
  const WorkspaceDropSurface({
    super.key,
    required this.controller,
    required this.camera,
    required this.index,
    required this.child,
  });

  final WorkspaceTreeController controller;
  final TransformationController camera;
  final CanvasSceneIndex index;
  final Widget child;

  @override
  State<WorkspaceDropSurface> createState() => _WorkspaceDropSurfaceState();
}

class _WorkspaceDropSurfaceState extends State<WorkspaceDropSurface>
    with SingleTickerProviderStateMixin {
  static const _drop = PlanningDropService();
  late final _pan = WorkspaceEdgePan(this, _scroll);
  WorkspaceTreeController get c => widget.controller;
  WorkspaceDragData? _drag;
  Offset _point = Offset.zero;

  bool _allowed(WorkspaceDragData data) =>
      data.matches(c) &&
      !c.tasksOnly &&
      c.layout.ready &&
      !c.layout.active &&
      !c.editor.multi &&
      !c.editor.panning &&
      c.editor.editing == null;

  Offset _local(Offset global) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(global);

  void _move(DragTargetDetails<WorkspaceDragData> details) {
    final data = details.data;
    if (!_allowed(data)) return _clear();
    final point = _local(details.offset);
    setState(() {
      _drag = data;
      _point = point;
    });
    if ((details.offset - data.origin).distance < 3) {
      _pan.stop();
    } else {
      _pan.track(point, context.size!);
    }
  }

  bool _scroll(Offset delta) {
    final drag = _drag;
    if (drag == null || !_allowed(drag)) {
      _clear();
      return false;
    }
    final layout = widget.index.layout;
    final drawing = MatrixUtils.transformRect(
      widget.camera.value,
      Rect.fromLTWH(0, 0, layout.canvasWidth, layout.canvasHeight),
    );
    final shift = WorkspaceEdgePan.limit(delta, drawing, context.size!);
    if (shift.distanceSquared < 1e-10) return false;
    WorkspaceEdgePan.translate(widget.camera, shift);
    return true;
  }

  void _clear() {
    _pan.stop();
    if (_drag != null) setState(() => _drag = null);
  }

  CanvasCard? _hit(Offset point) {
    final position = widget.camera.toScene(point);
    final card = widget.index.hit(position.dx, position.dy);
    return card?.node.kind == DisplayKind.archive ? null : card;
  }

  void _accept(DragTargetDetails<WorkspaceDragData> details) {
    final data = details.data;
    _clear();
    if (!_allowed(data)) return;
    final point = _local(details.offset);
    final card = context.size!.contains(point) ? _hit(point) : null;
    if (card == null) {
      if (c.byTime) planningMessage(context, timeDropHint);
      return;
    }
    final task = data.task!;
    if (!c.byTime && _drop.parentFor(c.data, task, card.node) == null) return;
    unawaited(dropWorkspaceTask(context, c, task, card.node));
  }

  Widget _highlight(BuildContext context, WorkspaceDragData drag) {
    if (!_allowed(drag)) return const SizedBox.shrink();
    final task = drag.task!;
    final card = _hit(_point);
    String? target;
    if (card != null) {
      if (c.byTime) {
        target = _drop.periodFor(c.data, task, card.node);
      } else if (_drop.parentFor(c.data, task, card.node) != null) {
        target = card.node.title;
      }
    }
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (card != null && (target != null || c.byTime))
            _outline(context, card, invalid: target == null),
          CustomSingleChildLayout(
            delegate: _DragLabelPosition(_point),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: WorkspaceDragLabel(
                time: c.byTime,
                task: task,
                destination: target,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _outline(
    BuildContext context,
    CanvasCard card, {
    required bool invalid,
  }) {
    final t = context.tokens;
    final rect = MatrixUtils.transformRect(
      widget.camera.value,
      Rect.fromLTWH(card.x, card.y, card.width, card.height),
    );
    return Positioned.fromRect(
      rect: rect,
      child: DecoratedBox(
        key: ValueKey('drop-${card.node.nodeId}'),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(
            color: invalid ? t.semanticOverdue : t.accentPrimary,
            width: (rect.height / 4).clamp(1.0, 3.0) * t.borderWidth,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DragTarget<WorkspaceDragData>(
    hitTestBehavior: HitTestBehavior.opaque,
    onWillAcceptWithDetails: (d) => _allowed(d.data),
    onMove: _move,
    onLeave: (_) => _clear(),
    onAcceptWithDetails: _accept,
    builder: (_, _, _) => Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_drag case final drag?)
          ListenableBuilder(
            listenable: widget.camera,
            builder: (context, _) => _highlight(context, drag),
          ),
      ],
    ),
  );
}

/// Keep the feedback inside the canvas and away from the finger and the
/// destination. A narrow landscape viewport can have very little headroom.
class _DragLabelPosition extends SingleChildLayoutDelegate {
  const _DragLabelPosition(this.point);
  final Offset point;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const gap = 48.0;
    final end = size.width - childSize.width;
    final bottom = size.height - childSize.height;
    final x = point.dx > childSize.width + gap
        ? point.dx - gap - childSize.width
        : point.dx + gap < end
        ? point.dx + gap
        : point.dx - childSize.width / 2;
    final above = point.dy - gap - childSize.height;
    final y = above >= 0 ? above : point.dy + gap;
    return Offset(x.clamp(0.0, end), y.clamp(0.0, bottom));
  }

  @override
  bool shouldRelayout(_DragLabelPosition oldDelegate) =>
      oldDelegate.point != point;
}
