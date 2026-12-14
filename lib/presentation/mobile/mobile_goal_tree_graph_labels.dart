part of 'mobile_goal_tree_graph_scene.dart';

/// Keep the collapsed count out of the ellipsized title. Small roots only get
/// one line, and only when at least one real glyph fits inside the frame.
extension _TreeOverviewLabels on _TreeScenePainter {
  static const double _fontSize = 11.5;

  void _paintLabel(
    Canvas canvas,
    TreeGraphNodeLayout node,
    Rect space, {
    required double swatch,
    required bool overdue,
    required bool focused,
    required double opacity,
  }) {
    final bool semantic = scale >= _kSemanticOverviewScale;
    final double markerWidth = swatch > 0 ? swatch + tokens.space1 : 0;
    if (space.height < _fontSize || space.width - markerWidth < _fontSize) {
      return;
    }
    final TaskItem task = node.node.task;
    final bool finished = task.isCancelled || task.isDone;
    final bool muted = finished || node.node.isViewHidden;
    final String count = node.isCollapsed && node.hiddenDescendantCount > 0
        ? '+${node.hiddenDescendantCount}'
        : '';
    final TextStyle base = labelStyle.copyWith(
      fontSize: _fontSize,
      height: 1.2,
      fontWeight: FontWeight.w500,
    );
    final headerStyle = base.copyWith(
      color:
          (muted
                  ? tokens.textSecondary
                  : overdue
                  ? tokens.semanticOverdue
                  : tokens.accentPrimary)
              .withValues(alpha: opacity),
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final prefix = [
      task.granularity.label,
      if (count.isNotEmpty) count,
      if (overdue) '逾期',
    ].join(' ');
    final headerSpace = space.width - markerWidth;
    TextPainter? header;
    if (semantic && task.deferCount > 0) {
      // Never ellipsize a period change into a misleading partial date.
      header = _labelPainter(
        '$prefix ${PeriodFormatters.compactDeferRange(task)}',
        headerStyle,
        headerSpace,
        1,
      );
      if (header?.didExceedMaxLines ?? false) {
        header?.dispose();
        header = null;
      }
    }
    if (header == null && (semantic || count.isNotEmpty)) {
      final label = task.deferCount > 0 ? '$prefix 顺延' : prefix;
      header = _labelPainter(
        semantic ? label : count,
        headerStyle,
        headerSpace,
        1,
      );
    }
    final double headerHeight = semantic ? header?.height ?? 0 : 0;
    final double headerWidth = !semantic && header != null
        ? header.width + tokens.space1
        : 0;
    final double titleWidth = semantic
        ? space.width
        : space.width - markerWidth - headerWidth;
    final int lines = semantic && space.height - headerHeight >= _fontSize * 2.5
        ? 2
        : 1;
    final TextPainter? title = titleWidth < _fontSize
        ? null
        : _labelPainter(
            task.title,
            base.copyWith(
              color: (muted ? tokens.textSecondary : tokens.textPrimary)
                  .withValues(alpha: opacity),
              fontWeight: focused || node.depth == 0
                  ? FontWeight.w600
                  : FontWeight.w500,
              decoration: finished
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
              decorationColor: tokens.textMuted.withValues(alpha: opacity),
            ),
            titleWidth,
            lines,
          );
    final double height = semantic
        ? headerHeight + (title?.height ?? 0)
        : math.max(header?.height ?? 0, title?.height ?? 0);
    if (height <= space.height) {
      final double top = space.center.dy - height / 2;
      if (header != null) {
        final double left = semantic
            ? space.left
            : space.right - markerWidth - header.width;
        header.paint(canvas, Offset(left, top));
      }
      title?.paint(canvas, Offset(space.left, top + headerHeight));
    }
    title?.dispose();
    header?.dispose();
  }

  TextPainter? _labelPainter(
    String text,
    TextStyle style,
    double width,
    int lines,
  ) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textWidthBasis: TextWidthBasis.longestLine,
      textAlign: TextAlign.left,
      maxLines: lines,
      ellipsis: '…',
    )..layout(maxWidth: width);
    if (painter.didExceedMaxLines &&
        painter
            .getBoxesForSelection(
              TextSelection(baseOffset: 0, extentOffset: text.length),
            )
            .isEmpty) {
      painter.dispose();
      return null;
    }
    return painter;
  }
}
