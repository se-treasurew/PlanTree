part of 'mobile_goal_tree_graph_scene.dart';

class _TreeSceneBackdrop extends StatelessWidget {
  const _TreeSceneBackdrop({
    required this.scene,
    required this.visible,
    required this.detailed,
    required this.drag,
  });

  final MobileGoalTreeScene scene;
  final Rect visible;
  final bool detailed;
  final _TreeDragSession? drag;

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
              overview: !detailed,
              focusedTaskId: scene.focusedTaskId,
              tokens: context.tokens,
              labelStyle: Theme.of(context).textTheme.bodyMedium!,
              direction: Directionality.of(context),
              drag: drag,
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
    required this.drag,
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
  final _TreeDragSession? drag;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    final double clampedScale = scale.clamp(0.45, 2.0);
    final TreeGraphEdgePainter edges = TreeGraphEdgePainter(
      edges: layout.edges,
      orientation: layout.orientation,
      tokens: tokens,
      previewEdge: drag?.previewEdge,
      strokeWidth: 1.25 / clampedScale,
      dotRadius: 2.5 / clampedScale,
    );
    edges.paint(canvas, Size(layout.canvasWidth, layout.canvasHeight));
    if (overview) _paintOverview(canvas);
    canvas.restore();
  }

  void _paintOverview(Canvas canvas) {
    final Paint fill = Paint();
    final Paint stripe = Paint();
    final Paint border = Paint()..style = PaintingStyle.stroke;
    final bool showSemanticTier = scale >= 0.38;
    for (final TreeGraphNodeLayout node in layout.nodes) {
      final Rect rect = treeNodeBounds(node);
      if (!rect.overlaps(visible)) continue;
      final TaskItem task = node.node.task;
      final bool selected = task.id == focusedTaskId;
      final bool muted =
          node.node.isViewHidden || task.isDone || task.isCancelled;
      final _TreeDragSession? activeDrag = drag;
      final bool isSource = identical(activeDrag?.source, node);
      final bool isHovered = identical(activeDrag?.target, node);
      final bool isEligible =
          activeDrag != null &&
          !isSource &&
          activeDrag.isEligibleTarget(node);
      final double alpha = activeDrag == null
          ? 1.0
          : (isSource ? 0.35 : (isEligible || isHovered ? 1.0 : 0.4));

      final RRect shape = RRect.fromRectAndRadius(
        rect,
        Radius.circular(tokens.radiusMd),
      );
      fill.color = (isHovered || selected || node.isCollapsed
              ? tokens.bgSelected
              : tokens.bgSurface)
          .withValues(alpha: alpha);
      border
        ..strokeWidth = (isHovered ? 2.0 : tokens.borderWidth) / scale
        ..color = (isHovered || selected || node.isCollapsed
                ? tokens.accentPrimary
                : isEligible
                ? tokens.accentPrimary.withValues(alpha: 0.65)
                : tokens.borderStrong)
            .withValues(alpha: alpha);
      canvas.drawRRect(shape, fill);
      canvas.drawRRect(shape, border);

      // Left granularity/status accent strip keeps visual semantics consistent
      // across both semantic overview (0.38–0.72) and structural minimap (<0.38).
      stripe.color = _accentColor(task, node.node.isViewHidden)
          .withValues(alpha: alpha);
      final RRect strip = RRect.fromRectAndCorners(
        Rect.fromLTWH(rect.left, rect.top, 4 / scale.clamp(0.4, 1.0), rect.height),
        topLeft: Radius.circular(tokens.radiusMd),
        bottomLeft: Radius.circular(tokens.radiusMd),
      );
      canvas.drawRRect(strip, stripe);

      final color = task.color;
      if (color != null) {
        final double side = (tokens.space2 / scale).clamp(tokens.space2, tokens.space4);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(rect.right - side - tokens.space1, rect.top + tokens.space1, side, side),
            Radius.circular(tokens.radiusSm),
          ),
          fill..color = tokens.taskColor(color).withValues(alpha: alpha),
        );
      }

      final bool drawLabel =
          showSemanticTier ||
          node.depth == 0 ||
          _isReadableCompactNode(rect.size * scale);
      if (!drawLabel) continue;
      final String prefix = showSemanticTier ? '${task.granularity.label} · ' : '';
      final String suffix =
          node.isCollapsed && node.hiddenDescendantCount > 0
          ? ' +${node.hiddenDescendantCount}'
          : '';
      final TextPainter label = TextPainter(
        text: TextSpan(
          text: '$prefix${task.title}$suffix',
          style: labelStyle.copyWith(
            color: (muted ? tokens.textMuted : tokens.textPrimary)
                .withValues(alpha: alpha),
            fontSize: (11.5 / scale).clamp(13.0, 28.0),
            fontWeight: selected || node.depth == 0
                ? FontWeight.w600
                : FontWeight.w500,
            decoration: task.isDone || task.isCancelled
                ? TextDecoration.lineThrough
                : TextDecoration.none,
            decorationColor: tokens.textMuted,
          ),
        ),
        textDirection: direction,
        textAlign: TextAlign.left,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: math.max(24, rect.width - tokens.space4 * 2));
      label.paint(
        canvas,
        Offset(
          rect.left + tokens.space3 + 4,
          rect.center.dy - label.height / 2,
        ),
      );
      label.dispose();
    }
  }

  Color _accentColor(TaskItem task, bool hidden) {
    if (hidden || task.isCancelled) return tokens.textMuted;
    if (task.isDone) return tokens.semanticDone;
    if (task.deferCount > 0) return tokens.semanticOverdue;
    return switch (task.granularity) {
      Granularity.year => tokens.accentPrimary,
      Granularity.month => tokens.accentPrimary.withValues(alpha: 0.72),
      Granularity.week => tokens.accentPrimary.withValues(alpha: 0.45),
      Granularity.day => tokens.borderStrong,
    };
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
      !identical(drag, oldDelegate.drag) ||
      drag?.target != oldDelegate.drag?.target ||
      labelStyle != oldDelegate.labelStyle ||
      direction != oldDelegate.direction;
}
