import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/services/tree_graph_layout_service.dart';

/// Paints smooth cubic Bezier tree branches connecting parent and child nodes
/// in [TreeGraphCanvas].
class TreeGraphEdgePainter extends CustomPainter {
  const TreeGraphEdgePainter({
    required this.edges,
    required this.orientation,
    required this.tokens,
  });

  final List<TreeGraphEdgeLayout> edges;
  final TreeGraphOrientation orientation;
  final AppTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    if (edges.isEmpty) {
      return;
    }

    final Paint linePaint = Paint()
      ..color = tokens.borderStrong
      ..strokeWidth = 1.25
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final Paint dotPaint = Paint()
      ..color = tokens.borderStrong
      ..style = PaintingStyle.fill;

    final bool isHorizontal = orientation == TreeGraphOrientation.horizontal;

    for (final TreeGraphEdgeLayout edge in edges) {
      final Path path = Path()..moveTo(edge.fromX, edge.fromY);
      if (isHorizontal) {
        final double midX = (edge.fromX + edge.toX) / 2.0;
        path.cubicTo(
          midX,
          edge.fromY,
          midX,
          edge.toY,
          edge.toX,
          edge.toY,
        );
      } else {
        final double midY = (edge.fromY + edge.toY) / 2.0;
        path.cubicTo(
          edge.fromX,
          midY,
          edge.toX,
          midY,
          edge.toX,
          edge.toY,
        );
      }
      canvas.drawPath(path, linePaint);
      canvas.drawCircle(Offset(edge.toX, edge.toY), 2.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant TreeGraphEdgePainter oldDelegate) {
    return oldDelegate.edges != edges ||
        oldDelegate.orientation != orientation ||
        oldDelegate.tokens != tokens;
  }
}
