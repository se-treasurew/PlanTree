part of 'preview_scene_painter.dart';

/// Turn inside the first gutter even if the two cards skip one or two columns.
/// This keeps the horizontal part on the child's own row, away from siblings.
extension _TimeLinks on SceneBranches {
  void _drawTimeLinks(Canvas canvas, Set<String> selected) {
    final ordinary = Path(), past = Path(), focus = Path();
    bool historical(TreeGraphEdgeLayout e) =>
        index.card(e.toTaskId)?.node.record != null;

    void trace(TreeGraphEdgeLayout edge, Path path) {
      final x = edge.fromX, y = edge.fromY;
      final end = edge.toX, bottom = edge.toY;
      final gap = ((end - x) / 2).clamp(0.0, 16.0);
      final mid = x + gap;
      final radius = ((bottom - y).abs() / 2).clamp(0.0, 5.0);
      final bend = radius * (bottom - y).sign;
      path
        ..moveTo(x, y)
        ..lineTo(mid - radius, y)
        ..quadraticBezierTo(mid, y, mid, y + bend)
        ..lineTo(mid, bottom - bend)
        ..quadraticBezierTo(mid, bottom, mid + radius, bottom);
      if (historical(edge)) {
        // Only dash the tip, keeping the cost independent of branch height.
        for (var p = mid + radius; p < end; p += 8) {
          path
            ..moveTo(p, bottom)
            ..lineTo((p + 4).clamp(p, end), bottom);
        }
      } else {
        path.lineTo(end, bottom);
      }
    }

    for (final edge in visible.edges) {
      if (selected.contains(edge.toTaskId)) continue;
      trace(edge, historical(edge) ? past : ordinary);
    }
    // The incoming index also includes paths bundled into shared rails.
    for (final id in selected) {
      if (index.incoming(id) case final edge?) trace(edge, focus);
    }
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = tokens.borderStrong;
    canvas
      ..drawPath(ordinary, ink)
      ..drawPath(past, ink..color = tokens.textMuted)
      ..drawPath(
        focus,
        ink
          ..color = tokens.accentPrimary
          ..strokeWidth = width * 1.5,
      );
  }
}
