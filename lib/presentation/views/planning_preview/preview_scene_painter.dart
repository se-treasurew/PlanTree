import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/canvas_layer.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../tree_review/tree_graph_edge_painter.dart';
import 'preview_controller.dart';
import 'preview_label.dart';
import 'preview_viewport.dart';

part 'time_lane_painter.dart';

/// Paint only the query result, leaving the scene's full extent and origin
/// untouched. Compact phone connectors intentionally omit terminal dots.
class SceneBranches extends CustomPainter {
  const SceneBranches(
    this.index,
    this.visible,
    this.compact,
    this.tokens,
    this.width, {
    this.timePath,
  });

  final Set<String>? timePath;

  final CanvasSceneIndex index;
  final CanvasSlice visible;
  final bool compact;
  final AppTokens tokens;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (timePath == null && visible.edges.isNotEmpty) {
      final ordinary = compact
          ? CompactEdges(visible.edges, tokens.borderStrong, width)
          : TreeGraphEdgePainter(
              edges: visible.edges,
              orientation: index.layout.orientation,
              tokens: tokens,
              strokeWidth: width,
            );
      ordinary.paint(canvas, size);
    }
    if (visible.segments.isEmpty && timePath == null) return;
    final pen = Paint()
      ..color = tokens.borderStrong
      ..strokeWidth = width;
    final lines = Path();
    for (final segment in visible.segments) {
      final end = Offset(segment.x2, segment.y2);
      lines
        ..moveTo(segment.x1, segment.y1)
        ..lineTo(end.dx, end.dy);
      if (segment.terminal && !compact) canvas.drawCircle(end, 2.5, pen);
    }
    canvas.drawPath(lines, pen..style = PaintingStyle.stroke);
    if (timePath case final path?) _drawTimeLinks(canvas, path);
  }

  @override
  bool shouldRepaint(SceneBranches old) =>
      old.visible != visible ||
      old.compact != compact ||
      old.tokens != tokens ||
      old.width != width ||
      old.index != index ||
      old.timePath != timePath;
}

/// In a dense view a row may occupy only two screen pixels. Do not lay out
/// text or icons that will be subpixel. Use the same status and layer colors.
class SceneMarkers extends CustomPainter {
  const SceneMarkers(
    this.index,
    this.nodes,
    this.controller,
    this.tokens,
    this.zoom,
    this._colors,
  );

  final CanvasSceneIndex index;
  final List<CanvasCard> nodes;
  final WorkspaceTreeController controller;
  final AppTokens tokens;
  final double zoom;
  final Map<String, Color> _colors;

  @override
  bool hitTest(Offset position) => index.hit(position.dx, position.dy) != null;

  /// The scene owns this palette for one controller build. Reuse dates and
  /// status colors across camera ticks, never across data or layer changes.
  Color colorFor(TreeDisplayNode node) {
    final layers = controller.layers;
    return _colors[node.nodeId] ??=
        layers.contextOnly(node) || node.kind == DisplayKind.archive
        ? tokens.textMuted
        : PreviewLabel.forNode(
            node,
            controller.data.today,
            tokens,
            colors: layers.shows(CanvasLayer.colors),
          ).color;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint();
    final pixel = tokens.borderWidth / zoom;
    final motion = controller.layout.motion.value?.ids;
    void paintCard(CanvasCard item, bool selected) {
      final node = item.node;
      final rect = Rect.fromLTWH(item.x, item.y, item.width, item.height);
      final color = colorFor(node);
      final border = selected ? tokens.accentPrimary : color;
      final width = pixel.clamp(tokens.borderWidth, item.height * .3);
      ink
        ..style = PaintingStyle.fill
        ..color = selected ? tokens.bgSelected : tokens.bgSurface;
      canvas.drawRect(rect, ink);
      ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = border;
      canvas.drawRect(rect.deflate(width / 2), ink);
      ink
        ..style = PaintingStyle.fill
        ..color = color;
      canvas.drawRect(
        Rect.fromLTWH(
          item.x,
          item.y,
          item.width * (selected ? .5 : .2),
          item.height,
        ),
        ink,
      );
      if (controller.layout.locked(node.nodeId)) {
        canvas.drawRect(
          Rect.fromLTWH(
            rect.right - item.height / 2,
            rect.top,
            item.height / 2,
            item.height,
          ),
          ink..color = tokens.accentPrimary,
        );
      }
    }

    // Match the selection-aware z-order used by hit testing and full cards.
    final raised = <CanvasCard>[];
    for (final item in nodes) {
      if (controller.editor.selected(item.node) ||
          motion?.contains(item.node.nodeId) == true) {
        raised.add(item);
      } else {
        paintCard(item, false);
      }
    }
    for (final item in raised) {
      paintCard(item, true);
    }
  }

  @override
  bool shouldRepaint(SceneMarkers old) => true;
}
