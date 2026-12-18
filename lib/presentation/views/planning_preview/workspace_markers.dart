import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/canvas_layout_service.dart';
import 'preview_controller.dart';
import 'workspace_commands.dart';
import 'workspace_node_drag.dart';
import 'workspace_task_drag.dart';

/// One hit-tested gesture surface, regardless of how many markers are shown.
/// Let empty space fall through to the viewer and the nearby picker.
class WorkspaceMarkers extends StatelessWidget {
  const WorkspaceMarkers({
    super.key,
    required this.index,
    required this.controller,
    required this.pick,
    required this.open,
    required this.child,
  });

  final CanvasSceneIndex index;
  final WorkspaceTreeController controller;
  final GestureTapUpCallback pick;
  final ValueChanged<TreeDisplayNode> open;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    Offset local(Offset global) =>
        (context.findRenderObject()! as RenderBox).globalToLocal(global);
    Widget taps(Widget body) => GestureDetector(
      onTapUp: pick,
      onSecondaryTapUp: (details) {
        final global = details.globalPosition;
        final point = local(global);
        final node = index
            .hit(point.dx, point.dy, raised: c.layout.selection)
            ?.node;
        if (node != null) {
          unawaited(nodeMenu(context, c, node, global, () => open(node)));
        }
      },
      child: body,
    );

    if (c.editor.editing != null || !c.layout.ready) return taps(child);
    if (c.layout.active) {
      return WorkspaceNodeDrag.markers(
        controller: c,
        index: index,
        child: taps(child),
      );
    }
    if (c.editor.multi) return taps(child);
    final source = _TaskHits(index, c);
    return taps(
      Stack(
        fit: StackFit.expand,
        children: [
          child,
          WorkspaceTaskDrag(
            controller: c,
            sourceAt: (global) => source.at(local(global)),
            child: CustomPaint(painter: source),
          ),
        ],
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
