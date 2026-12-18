import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import 'workspace_map_geometry.dart';

/// Static drawing is isolated from camera repaints. Only the viewport frame
/// changes while navigating with a wheel, a pinch or the map itself.
class WorkspaceMapPainter extends CustomPainter {
  WorkspaceMapPainter(this.layout, this.geometry, this.tokens, this.selected);

  final ForestLayout<TreeDisplayNode> layout;
  final WorkspaceMapGeometry geometry;
  final AppTokens tokens;
  final Set<String> selected;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = tokens.borderStrong
      ..strokeWidth = tokens.borderWidth;
    final point = geometry.toMap;
    final path = Path();
    for (final edge in layout.edges) {
      final a = point(Offset(edge.fromX, edge.fromY));
      final b = point(Offset(edge.toX, edge.toY));
      path.moveTo(a.dx, a.dy);
      if (edge.elbow) path.lineTo(a.dx, b.dy);
      path.lineTo(b.dx, b.dy);
    }
    canvas.drawPath(path, ink..style = PaintingStyle.stroke);
    ink.style = PaintingStyle.fill;
    final focus = <Rect>[];
    for (final card in layout.nodes) {
      final node = card.node;
      final bounds = Rect.fromCenter(
        center: point(
          Offset(card.x + card.width / 2, card.y + card.height / 2),
        ),
        width: math.max(2, card.width * geometry.scale),
        height: math.max(1.5, card.height * geometry.scale),
      );
      if (selected.contains(node.nodeId)) {
        focus.add(bounds);
        continue;
      }
      ink.color = switch (node.kind) {
        DisplayKind.goal ||
        DisplayKind.period => tokens.accentPrimary.withValues(alpha: .58),
        DisplayKind.task => tokens.textSecondary,
        _ => tokens.borderStrong,
      };
      canvas.drawRect(bounds, ink);
    }
    ink.color = tokens.accentPrimary;
    for (final rect in focus) {
      canvas.drawRect(rect.inflate(tokens.borderWidth), ink);
    }
  }

  @override
  bool shouldRepaint(WorkspaceMapPainter old) =>
      old.layout != layout || old.tokens != tokens || old.selected != selected;
}

class WorkspaceMapWindow extends CustomPainter {
  WorkspaceMapWindow(this.camera, this.viewport, this.geometry, this.tokens)
    : super(repaint: camera);
  final TransformationController camera;
  final Size viewport;
  final WorkspaceMapGeometry geometry;
  final AppTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = geometry.visibleRect(camera.value, viewport);
    final window = bounds.intersect(geometry.content);
    final color = tokens.accentPrimary;
    final ink = Paint()..color = color.withValues(alpha: .10);
    if (window.isEmpty) {
      canvas.drawCircle(
        geometry.toMap(geometry.toScene(bounds.center)),
        3,
        ink..color = color,
      );
      return;
    }
    final frame = Rect.fromCenter(
      center: window.center,
      width: math.max(3, window.width),
      height: math.max(3, window.height),
    );
    canvas.drawRect(frame, ink);
    canvas.drawRect(
      frame,
      ink
        ..color = color
        ..strokeWidth = 1.5 * tokens.borderWidth
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(WorkspaceMapWindow old) =>
      old.camera != camera ||
      old.viewport != viewport ||
      old.geometry != geometry ||
      old.tokens != tokens;
}
