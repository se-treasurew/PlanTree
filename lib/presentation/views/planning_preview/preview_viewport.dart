import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../tree_review/tree_graph_edge_painter.dart';
import 'preview_controller.dart';
import 'workspace_map_geometry.dart';

extension SceneCamera on TransformationController {
  Rect sceneRect(Size size) => Rect.fromPoints(
    toScene(Offset.zero),
    toScene(size.bottomRight(Offset.zero)),
  );
}

extension SceneWindow on Rect {
  CanvasBounds get sceneBounds => CanvasBounds(left, top, right, bottom);
}

/// Keep the context around a focused card on screen. Clamping avoids a large
/// empty margin beside the first/last branch at a readable scale.
class PreviewViewport {
  const PreviewViewport(this.size, this.layout);
  final Size size;
  final ForestLayout<TreeDisplayNode> layout;

  static const minZoom = .025;
  static const maxZoom = 2.5;

  // Only auto-framing needs a clear strip for the collapsed map controls.
  // Zoom, drag and map jumps still use the centre of the entire viewport.
  PreviewViewport get clearOfMap => size.width < 600 && size.height >= 400
      ? PreviewViewport(Size(size.width, size.height - 64), layout)
      : this;

  double get fit => math
      .min(
        1.15,
        math.min(
          size.width / layout.canvasWidth,
          math.max(1.0, size.height - 58) / layout.canvasHeight,
        ),
      )
      .clamp(minZoom, maxZoom);
  Offset get center => Offset(size.width / 2, (size.height - 58) / 2);
  Offset get midpoint =>
      Offset(layout.canvasWidth / 2, layout.canvasHeight / 2);

  bool containsDiagram(Matrix4 camera) {
    final rect = MatrixUtils.transformRect(
      camera,
      Rect.fromLTWH(0, 0, layout.canvasWidth, layout.canvasHeight),
    );
    return rect.left >= -1 &&
        rect.right <= size.width + 1 &&
        rect.top >= -1 &&
        rect.bottom <= size.height - 58 + 1;
  }

  bool hasVisibleNode(Matrix4 camera) {
    final inverse = Matrix4.tryInvert(camera);
    if (inverse == null) return false;
    final visible = MatrixUtils.transformRect(
      inverse,
      Rect.fromLTWH(0, 0, size.width, size.height - 58),
    );
    return layout.nodes.any(
      (node) => visible.overlaps(
        Rect.fromLTWH(node.x, node.y, node.width, node.height),
      ),
    );
  }

  Matrix4 move(Offset target, double zoom) => WorkspaceMapGeometry.centerOn(
    target,
    zoom,
    Size(size.width, size.height - 58),
  );

  Matrix4 frame({
    required PreviewController? selection,
    required Matrix4? saved,
    required bool compact,
    required bool auto,
  }) {
    if (!auto &&
        selection is WorkspaceTreeController &&
        selection.editor.multi) {
      final ids = selection.editor.nodeIds;
      Rect? bounds;
      for (final n in layout.nodes) {
        if (!ids.contains(n.node.nodeId)) continue;
        final r = Rect.fromLTWH(n.x, n.y, n.width, n.height);
        bounds = bounds?.expandToInclude(r) ?? r;
      }
      if (bounds == null) return move(midpoint, fit);
      final box = bounds.inflate(16);
      final zoom = math.min(
        size.width / box.width,
        (size.height - 58) / box.height,
      );
      return move(box.center, zoom.clamp(minZoom, 1.15));
    }
    final nodeId = selection?.selected?.nodeId;
    final timeColumns =
        selection is WorkspaceTreeController &&
        selection.timeLanes &&
        !selection.layout.active;
    final portrait = timeColumns && size.width < 600;
    final readableFit =
        fit >=
        (portrait
            ? .90 * size.width / layout.canvasWidth
            : timeColumns
            ? .55
            : compact
            ? .70
            : .65);
    // Paging can leave no selection at all. In a busy month show the first
    // visible arrangement at reading size, without selecting it for the user.
    // The explicit fit button still zooms all the way out.
    final target = nodeId != null
        ? layout.nodes.where((n) => n.node.nodeId == nodeId).firstOrNull
        : auto && !readableFit
        ? layout.nodes.where((n) => n.node.taskId != null).firstOrNull ??
              layout.nodes.firstOrNull
        : null;
    if (target == null) return move(midpoint, fit);
    final rect = Rect.fromLTWH(target.x, target.y, target.width, target.height);
    final visibleArea = Rect.fromLTWH(0, 0, size.width, size.height - 58);
    if (saved != null && nodeId != null) {
      final visible = MatrixUtils.transformRect(saved, rect);
      if (visibleArea.contains(visible.topLeft) &&
          visibleArea.contains(visible.bottomRight)) {
        return saved.clone();
      }
    }
    if (auto && readableFit) return move(midpoint, fit);
    final zoom = auto && timeColumns
        ? math.min(.85, size.width / layout.canvasWidth)
        : math.min(
            auto && !compact ? 0.85 : 1.0,
            size.width / (compact ? layout.canvasWidth : target.width + 16),
          );
    double clampCenter(double value, double limit, double half) {
      final extent = half / zoom;
      return limit <= extent * 2
          ? limit / 2
          : value.clamp(extent, limit - extent).toDouble();
    }

    final offset = Offset(
      clampCenter(rect.center.dx, layout.canvasWidth, center.dx),
      clampCenter(
        auto && timeColumns && nodeId == null ? 0 : rect.center.dy,
        layout.canvasHeight,
        center.dy,
      ),
    );
    return move(offset, zoom);
  }
}

class CompactEdges extends CustomPainter {
  const CompactEdges(this.edges, this.color, this.width);
  final List<TreeGraphEdgeLayout> edges;
  final Color color;
  final double width;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (final edge in edges) {
      traceTreeElbow(path, edge);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(CompactEdges old) =>
      old.edges != edges || old.color != color || old.width != width;
}
