part of 'mobile_goal_tree_graph_scene.dart';

class _TreeSceneBackdrop extends StatelessWidget {
  const _TreeSceneBackdrop({
    required this.scene,
    required this.visible,
    required this.previewEdge,
  });

  final MobileGoalTreeScene scene;
  final Rect visible;
  final TreeGraphEdgeLayout? previewEdge;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _TreeScenePainter(
              layout: scene.layout,
              visible: visible,
              offset: scene.viewport.translation,
              scale: scene.viewport.scale,
              overview: scene.viewport.scale < 1,
              focusedTaskId: scene.focusedTaskId,
              tokens: context.tokens,
              labelStyle: Theme.of(context).textTheme.bodyMedium!,
              direction: Directionality.of(context),
              previewEdge: previewEdge,
            ),
          ),
        ),
      ),
    );
  }
}

class _TreeScenePainter extends CustomPainter {
  const _TreeScenePainter({
    required this.layout,
    required this.visible,
    required this.offset,
    required this.scale,
    required this.overview,
    required this.focusedTaskId,
    required this.tokens,
    required this.labelStyle,
    required this.direction,
    required this.previewEdge,
  });

  final TreeGraphLayoutResult layout;
  final Rect visible;
  final Offset offset;
  final double scale;
  final bool overview;
  final String? focusedTaskId;
  final AppTokens tokens;
  final TextStyle labelStyle;
  final TextDirection direction;
  final TreeGraphEdgeLayout? previewEdge;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    final TreeGraphEdgePainter edges = TreeGraphEdgePainter(
      edges: layout.edges,
      orientation: layout.orientation,
      tokens: tokens,
      previewEdge: previewEdge,
    );
    edges.paint(canvas, Size(layout.canvasWidth, layout.canvasHeight));
    if (overview) _paintOverview(canvas);
    canvas.restore();
  }

  void _paintOverview(Canvas canvas) {
    final Paint fill = Paint();
    final Paint border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = tokens.borderWidth / scale;
    for (final TreeGraphNodeLayout node in layout.nodes) {
      final Rect rect = treeNodeBounds(node);
      if (!rect.overlaps(visible)) continue;
      final bool selected = node.node.task.id == focusedTaskId;
      final bool muted =
          node.node.isViewHidden ||
          node.node.task.isDone ||
          node.node.task.isCancelled;
      final RRect shape = RRect.fromRectAndRadius(
        rect,
        Radius.circular(tokens.radiusMd),
      );
      fill.color = selected || node.depth == 0
          ? tokens.bgSelected
          : tokens.bgSurface;
      border.color = selected || node.isCollapsed
          ? tokens.accentPrimary
          : tokens.borderStrong;
      canvas.drawRRect(shape, fill);
      canvas.drawRRect(shape, border);
      if (!_isReadableCompactNode(rect.size * scale)) continue;
      final String title = node.node.task.title;
      final TextPainter label = TextPainter(
        text: TextSpan(
          text: node.isCollapsed
              ? '$title +${node.hiddenDescendantCount}'
              : title,
          style: labelStyle.copyWith(
            color: muted ? tokens.textSecondary : tokens.textPrimary,
            fontSize: (11 / scale).clamp(14.0, 31.0),
          ),
        ),
        textDirection: direction,
        textAlign: TextAlign.center,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: rect.width - tokens.space3 * 2);
      label.paint(
        canvas,
        rect.center - Offset(label.width / 2, label.height / 2),
      );
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _TreeScenePainter oldDelegate) =>
      !identical(layout, oldDelegate.layout) ||
      visible != oldDelegate.visible ||
      offset != oldDelegate.offset ||
      scale != oldDelegate.scale ||
      overview != oldDelegate.overview ||
      focusedTaskId != oldDelegate.focusedTaskId ||
      tokens != oldDelegate.tokens ||
      previewEdge != oldDelegate.previewEdge ||
      labelStyle != oldDelegate.labelStyle ||
      direction != oldDelegate.direction;
}
