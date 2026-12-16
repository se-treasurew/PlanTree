import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../tree_review/tree_graph_edge_painter.dart';
import 'preview_controller.dart';
import 'preview_node.dart';
import 'preview_viewport.dart';
import 'workspace_node_drag.dart';

class PreviewScene extends StatelessWidget {
  const PreviewScene({
    super.key,
    required this.controller,
    required this.layout,
    required this.camera,
    required this.window,
    required this.scale,
    required this.compact,
    required this.onOpen,
  });
  final PreviewController controller;
  final ForestLayout<TreeDisplayNode> layout;
  final TransformationController camera;
  final Rect window;
  final double scale;
  final bool compact;
  final ValueChanged<TreeDisplayNode> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c is! WorkspaceTreeController) return _scene(context, null);
    return IgnorePointer(
      ignoring: c.editor.panning,
      child: !c.layout.active
          ? _scene(context, null)
          : ValueListenableBuilder<CanvasMove?>(
              valueListenable: c.layout.motion,
              builder: (context, move, _) => _scene(context, move),
            ),
    );
  }

  Widget _card(TreeDisplayNode node) {
    final c = controller;
    final child = PreviewNode(
      node: node,
      controller: c,
      onOpen: () => onOpen(node),
    );
    if (c is! WorkspaceTreeController ||
        !c.layout.active ||
        c.editor.editing != null) {
      return child;
    }
    return WorkspaceNodeDrag(
      controller: c,
      node: node,
      camera: camera,
      scale: scale,
      child: child,
    );
  }

  Widget _scene(BuildContext context, CanvasMove? move) {
    final t = context.tokens;
    final shown = move == null
        ? layout
        : const CanvasLayoutService().preview(layout, move, scale);
    final c = controller;
    final selected = c is WorkspaceTreeController && c.layout.active
        ? c.layout.selection
        : const <String>{};
    final cards = <Widget>[];
    final foreground = <Widget>[];
    for (final item in shown.nodes) {
      final id = item.node.nodeId;
      final bounds = Rect.fromLTWH(item.x, item.y, item.width, item.height);
      if (!window.overlaps(bounds) && move?.ids.contains(id) != true) continue;
      // Keep a selected card reachable when it overlaps another one.
      final layer = selected.contains(id) ? foreground : cards;
      layer.add(
        Positioned.fromRect(
          key: ValueKey(id),
          rect: bounds,
          child: _card(item.node),
        ),
      );
    }
    return SizedBox(
      width: shown.canvasWidth,
      height: shown.canvasHeight,
      child: CustomPaint(
        painter: compact
            ? CompactEdges(shown.edges, t.borderStrong, t.borderWidth)
            : TreeGraphEdgePainter(
                edges: shown.edges,
                orientation: shown.orientation,
                tokens: t,
              ),
        child: Stack(
          clipBehavior: Clip.none,
          children: cards..addAll(foreground),
        ),
      ),
    );
  }
}
