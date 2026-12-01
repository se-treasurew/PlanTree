import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/services/tree_graph_layout_service.dart';

/// Paints smooth cubic Bezier tree branches connecting parent and child nodes
/// in [TreeGraphCanvas], plus an optional indigo preview branch while dragging
/// a node to reparent it.
class TreeGraphEdgePainter extends CustomPainter {
  const TreeGraphEdgePainter({
    required this.edges,
    required this.orientation,
    required this.tokens,
    this.previewEdge,
  });

  final List<TreeGraphEdgeLayout> edges;
  final TreeGraphOrientation orientation;
  final AppTokens tokens;
  final TreeGraphEdgeLayout? previewEdge;

  @override
  void paint(Canvas canvas, Size size) {
    final bool isHorizontal = orientation == TreeGraphOrientation.horizontal;

    if (edges.isNotEmpty) {
      final Paint linePaint = Paint()
        ..color = tokens.borderStrong
        ..strokeWidth = 1.25
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final Paint dotPaint = Paint()
        ..color = tokens.borderStrong
        ..style = PaintingStyle.fill;

      for (final TreeGraphEdgeLayout edge in edges) {
        _drawEdge(canvas, edge, isHorizontal, linePaint, dotPaint, 2.5);
      }
    }

    if (previewEdge != null) {
      final Paint previewLine = Paint()
        ..color = tokens.accentPrimary
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final Paint previewDot = Paint()
        ..color = tokens.accentPrimary
        ..style = PaintingStyle.fill;
      _drawEdge(canvas, previewEdge!, isHorizontal, previewLine, previewDot, 3.5);
    }
  }

  void _drawEdge(
    Canvas canvas,
    TreeGraphEdgeLayout edge,
    bool isHorizontal,
    Paint linePaint,
    Paint dotPaint,
    double dotRadius,
  ) {
    final Path path = Path()..moveTo(edge.fromX, edge.fromY);
    if (isHorizontal) {
      final double midX = (edge.fromX + edge.toX) / 2.0;
      path.cubicTo(midX, edge.fromY, midX, edge.toY, edge.toX, edge.toY);
    } else {
      final double midY = (edge.fromY + edge.toY) / 2.0;
      path.cubicTo(edge.fromX, midY, edge.toX, midY, edge.toX, edge.toY);
    }
    canvas.drawPath(path, linePaint);
    canvas.drawCircle(Offset(edge.toX, edge.toY), dotRadius, dotPaint);
  }

  @override
  bool shouldRepaint(covariant TreeGraphEdgePainter oldDelegate) {
    return oldDelegate.edges != edges ||
        oldDelegate.orientation != orientation ||
        oldDelegate.tokens != tokens ||
        oldDelegate.previewEdge != previewEdge;
  }
}
