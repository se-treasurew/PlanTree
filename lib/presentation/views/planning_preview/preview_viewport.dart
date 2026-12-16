import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import 'preview_controller.dart';

/// Keep the context around a focused card on screen. Clamping avoids a large
/// empty margin beside the first/last branch at a readable scale.
class PreviewViewport {
  const PreviewViewport(this.size, this.layout);
  final Size size;
  final ForestLayout<TreeDisplayNode> layout;

  static const minZoom = .025;
  static const maxZoom = 2.5;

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

  Matrix4 move(Offset target, double zoom) {
    final d = center - target * zoom;
    // InteractiveViewer measures the largest of all three scale axes.
    // Leaving Z at 1 would turn every sub-100% zoom into 100% on the next step.
    return Matrix4.identity()
      ..translateByDouble(d.dx, d.dy, 0, 1)
      ..scaleByDouble(zoom, zoom, zoom, 1);
  }

  Matrix4 frame({
    required PreviewController? selection,
    required Matrix4? saved,
    required bool compact,
    required bool auto,
  }) {
    if (!auto &&
        selection is WorkspaceTreeController &&
        selection.editor.multi) {
      final ids = selection.editor.ids;
      Rect? bounds;
      for (final n in layout.nodes) {
        if (!ids.contains(n.node.task?.id)) continue;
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
    final readableFit = fit >= (compact ? 0.70 : 0.65);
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
    final zoom = math.min(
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
      clampCenter(rect.center.dy, layout.canvasHeight, center.dy),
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
      path
        ..moveTo(edge.fromX, edge.fromY)
        ..lineTo(edge.fromX, edge.toY - 5)
        ..quadraticBezierTo(edge.fromX, edge.toY, edge.fromX + 5, edge.toY)
        ..lineTo(edge.toX, edge.toY);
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
