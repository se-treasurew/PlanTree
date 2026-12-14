part of 'mobile_goal_tree_graph_scene.dart';

class _TreeSceneBackdrop extends StatelessWidget {
  const _TreeSceneBackdrop({
    required this.scene,
    required this.overdueIds,
    required this.visible,
    required this.detailed,
    required this.drag,
  });

  final MobileGoalTreeScene scene;
  final Set<String> overdueIds;
  final Rect visible;
  final bool detailed;
  final _TreeDragSession? drag;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            key: const ValueKey<String>('mobile_tree_backdrop'),
            painter: _TreeScenePainter(
              overdueIds: overdueIds,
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
              previewEdge: drag?.previewEdge,
            ),
          ),
        ),
      ),
    );
  }
}

class _TreeScenePainter extends CustomPainter {
  const _TreeScenePainter({
    required this.overdueIds,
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
    required this.drag,
  });

  final TreeGraphLayoutResult layout;
  final Set<String> overdueIds;
  final Rect visible;
  final Offset offset;
  final double scale;
  final bool overview;
  final String? focusedTaskId;
  final AppTokens tokens;
  final TextStyle labelStyle;
  final TextDirection direction;
  // Each drag mutates one session. Snapshot its edge for repaint comparisons.
  final TreeGraphEdgeLayout? previewEdge;
  final _TreeDragSession? drag;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(offset.dx, offset.dy);
    canvas.save();
    canvas.scale(scale);
    final double clampedScale = scale.clamp(0.45, 2.0);
    final TreeGraphEdgePainter edges = TreeGraphEdgePainter(
      edges: layout.edges,
      orientation: layout.orientation,
      tokens: tokens,
      previewEdge: previewEdge,
      strokeWidth: math.max(tokens.borderWidth / scale, 1.25 / clampedScale),
      dotRadius: 2.5 / clampedScale,
    );
    edges.paint(canvas, Size(layout.canvasWidth, layout.canvasHeight));
    canvas.restore();
    // Paint boxes and type in logical screen pixels, using the same camera
    // transform as the interactive cards and hit tests.
    if (overview) _paintOverview(canvas);
    canvas.restore();
  }

  void _paintOverview(Canvas canvas) {
    final Paint fill = Paint();
    final Paint stripe = Paint();
    final Paint border = Paint()..style = PaintingStyle.stroke;
    final _TreeDragSession? activeDrag = drag;
    final Radius radius = Radius.circular(tokens.radiusMd * scale);
    final double stripeWidth = tokens.space1 * math.min(1.0, scale / 0.4);
    for (final TreeGraphNodeLayout node in layout.nodes) {
      final Rect bounds = treeNodeBounds(node);
      if (!bounds.overlaps(visible)) continue;
      final Rect rect = (bounds.topLeft * scale) & (bounds.size * scale);
      final TaskItem task = node.node.task;
      final bool focused = task.id == focusedTaskId;
      final bool source = identical(activeDrag?.source, node);
      final bool hovered = previewEdge?.fromTaskId == task.id;
      final bool eligible =
          activeDrag != null && !source && activeDrag.isEligibleTarget(node);
      final double opacity = activeDrag == null || hovered || eligible
          ? 1.0
          : source
          ? 0.35
          : 0.42;
      final frame = mobileTreeNodeFrame(
        tokens,
        focused: focused,
        collapsed: node.isCollapsed,
        hovered: hovered,
        eligible: eligible,
        overview: true,
      );
      final RRect shape = RRect.fromRectAndRadius(rect, radius);
      canvas.drawRRect(
        shape,
        fill..color = frame.fill.withValues(alpha: opacity),
      );
      final overdue = overdueIds.contains(task.id);
      final Color accent = _accentColor(task, node.node.isViewHidden, overdue);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(rect.left, rect.top, stripeWidth, rect.height),
          topLeft: radius,
          bottomLeft: radius,
        ),
        stripe..color = accent.withValues(alpha: accent.a * opacity),
      );
      border
        ..strokeWidth = frame.width
        ..color = frame.border.withValues(alpha: frame.border.a * opacity);
      canvas.drawRRect(shape, border);

      final double swatch = task.color == null
          ? 0
          : math.min(tokens.space2, tokens.space4 * scale);
      if (task.color case final color?) {
        final double inset = math.min(tokens.space1, rect.height / 8);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              rect.right - swatch - inset,
              rect.top + inset,
              swatch,
              swatch,
            ),
            Radius.circular(tokens.radiusSm * scale),
          ),
          fill..color = tokens.taskColor(color).withValues(alpha: opacity),
        );
      }
      var left = rect.left + stripeWidth + tokens.space1;
      if (task.deferCount > 0 && scale < _kSemanticOverviewScale) {
        // At fit-to-screen zoom there is no room for the period label.
        // Reserve a double chevron without covering the task's color swatch.
        final size = math.min(tokens.space1, rect.height * 0.25);
        final y = rect.center.dy;
        final x = rect.left + stripeWidth + size * 0.75;
        final arrows = Path();
        for (final offset in [x, x + size * 1.25]) {
          arrows
            ..moveTo(offset, y - size)
            ..lineTo(offset + size, y)
            ..lineTo(offset, y + size);
        }
        canvas.drawPath(
          arrows,
          border
            ..strokeWidth = math.min(size, tokens.borderWidth * 1.5)
            ..color = tokens.accentPrimary.withValues(alpha: opacity),
        );
        left = x + size * 3;
      }
      if (scale >= _kSemanticOverviewScale || node.depth == 0) {
        _paintLabel(
          canvas,
          node,
          Rect.fromLTRB(
            left,
            rect.top + frame.width,
            rect.right - tokens.space1,
            rect.bottom - frame.width,
          ),
          swatch: swatch,
          overdue: overdue,
          focused: focused,
          opacity: opacity,
        );
      }
    }
  }

  Color _accentColor(TaskItem task, bool hidden, bool overdue) {
    if (hidden || task.isCancelled) return tokens.textMuted;
    if (task.isDone) return tokens.semanticDone;
    if (overdue) return tokens.semanticOverdue;
    return switch (task.granularity) {
      Granularity.year => tokens.accentPrimary,
      Granularity.month => tokens.accentPrimary.withValues(alpha: 0.72),
      Granularity.week => tokens.accentPrimary.withValues(alpha: 0.45),
      Granularity.day => tokens.borderStrong,
    };
  }

  @override
  bool shouldRepaint(covariant _TreeScenePainter oldDelegate) =>
      !identical(overdueIds, oldDelegate.overdueIds) ||
      !identical(layout, oldDelegate.layout) ||
      visible != oldDelegate.visible ||
      offset != oldDelegate.offset ||
      scale != oldDelegate.scale ||
      overview != oldDelegate.overview ||
      focusedTaskId != oldDelegate.focusedTaskId ||
      tokens != oldDelegate.tokens ||
      !identical(drag, oldDelegate.drag) ||
      previewEdge != oldDelegate.previewEdge ||
      labelStyle != oldDelegate.labelStyle ||
      direction != oldDelegate.direction;
}
