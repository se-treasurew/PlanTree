import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/planning_drop_service.dart';
import 'preview_controller.dart';
import 'workspace_commands.dart';
import 'workspace_gestures.dart';
import 'workspace_node_drag.dart';
import 'workspace_task_drag.dart';

/// One hit-tested gesture surface, regardless of how many markers are shown.
/// Let empty space fall through to the viewer and the nearby picker.
class WorkspaceMarkers extends StatefulWidget {
  const WorkspaceMarkers({
    super.key,
    required this.index,
    required this.controller,
    required this.camera,
    required this.scale,
    required this.pick,
    required this.open,
    required this.child,
  });

  final CanvasSceneIndex index;
  final WorkspaceTreeController controller;
  final TransformationController camera;
  final double scale;
  final GestureTapUpCallback pick;
  final ValueChanged<TreeDisplayNode> open;
  final Widget child;

  @override
  State<WorkspaceMarkers> createState() => _WorkspaceMarkersState();
}

class _WorkspaceMarkersState extends State<WorkspaceMarkers> {
  static const _drop = PlanningDropService();
  CanvasCard? _hover;
  WorkspaceTreeController get c => widget.controller;

  CanvasCard? _hit(Offset global) {
    final box = context.findRenderObject()! as RenderBox;
    final point = box.globalToLocal(global);
    return widget.index.hit(point.dx, point.dy, raised: c.layout.selection);
  }

  CanvasCard? _target(DragTargetDetails<WorkspaceDragData> details) {
    final card = _hit(details.offset);
    final task = details.data.task;
    if (card == null ||
        task == null ||
        c.saving ||
        c.editor.dragCancelled ||
        c.layout.active ||
        card.node.kind == DisplayKind.archive) {
      return null;
    }
    if (c.byTime || _drop.parentFor(c.data, task, card.node) != null) {
      return card;
    }
    return null;
  }

  void _mark(CanvasCard? card) {
    if (_hover != card) setState(() => _hover = card);
  }

  void _accept(DragTargetDetails<WorkspaceDragData> details) {
    _mark(null);
    final card = _target(details);
    if (card != null) {
      unawaited(dropWorkspaceTask(context, c, details.data.task!, card.node));
    }
  }

  Widget _taps(Widget child) => GestureDetector(
    onTapUp: widget.pick,
    onSecondaryTapUp: (d) {
      final node = _hit(d.globalPosition)?.node;
      if (node != null) {
        unawaited(
          nodeMenu(context, c, node, d.globalPosition, () => widget.open(node)),
        );
      }
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    if (c.editor.editing != null || !c.layout.ready) return _taps(widget.child);
    if (c.layout.active) {
      return WorkspaceNodeDrag.markers(
        controller: c,
        index: widget.index,
        camera: widget.camera,
        scale: widget.scale,
        child: _taps(widget.child),
      );
    }
    if (c.editor.multi) return _taps(widget.child);
    final t = context.tokens;
    final source = _TaskHits(widget.index, c);
    return _taps(
      DragTarget<WorkspaceDragData>(
        hitTestBehavior: HitTestBehavior.deferToChild,
        onWillAcceptWithDetails: (d) => d.data.task != null && !c.saving,
        onMove: (d) => _mark(_target(d)),
        onLeave: (_) => _mark(null),
        onAcceptWithDetails: _accept,
        builder: (_, incoming, _) {
          final hover = _hover;
          final dragging = c.draggingTime.value;
          final invalid =
              hover != null &&
              dragging != null &&
              _drop.periodFor(c.data, dragging, hover.node) == null;
          return Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              WorkspaceTaskDrag(
                controller: c,
                sourceAt: (global) {
                  final box = context.findRenderObject()! as RenderBox;
                  return source.at(box.globalToLocal(global));
                },
                child: CustomPaint(painter: source),
              ),
              if (hover != null && incoming.isNotEmpty)
                Positioned(
                  left: hover.x,
                  top: hover.y,
                  width: hover.width,
                  height: hover.height,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: invalid ? t.semanticOverdue : t.accentPrimary,
                          width: t.borderWidth * hover.height / 4,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Capture only a valid drag origin. A period, group or empty background must
/// still pan the viewer. The visual layer below handles taps on every marker.
class _TaskHits extends CustomPainter {
  _TaskHits(this.index, this.controller);
  final CanvasSceneIndex index;
  final WorkspaceTreeController controller;

  TaskItem? at(Offset position) {
    final node = index.hit(position.dx, position.dy)?.node;
    if (node == null) return null;
    if (controller.byTime &&
        (controller.layers.contextOnly(node) || node.task?.isTodo != true)) {
      return null;
    }
    return node.task;
  }

  @override
  bool hitTest(Offset position) => at(position) != null;
  @override
  void paint(Canvas canvas, Size size) {}
  @override
  bool shouldRepaint(_TaskHits old) => false;
}
