part of 'mobile_goal_tree_graph_scene.dart';

bool _isReadableCompactNode(Size projected) =>
    projected.width >= 56 && projected.height >= 24;

TreeGraphNodeLayout? _treeDragHit({
  required TreeGraphLayoutResult layout,
  required MobileGoalTreeViewport viewport,
  required Offset pointer,
  required double touchTargetMin,
}) {
  final Rect canvas = Offset.zero & viewport.viewportSize;
  if (!canvas.contains(pointer)) return null;
  final double scale = viewport.scale;
  final bool compact = scale < 1;
  final Offset scenePoint = viewport.sceneFromViewport(pointer);
  TreeGraphNodeLayout? paddedHit;
  bool ambiguous = false;
  for (final TreeGraphNodeLayout node in layout.nodes) {
    final Rect bounds = treeNodeBounds(node);
    final Size projected = bounds.size * scale;
    final bool largeEnough = !compact || _isReadableCompactNode(projected);
    if (bounds.contains(scenePoint)) return largeEnough ? node : null;
    if (!compact || !largeEnough || ambiguous) continue;

    final Rect screenBounds =
        viewport.viewportFromScene(bounds.topLeft) & projected;
    if (!screenBounds.overlaps(canvas)) continue;
    final Rect padded = Rect.fromCenter(
      center: screenBounds.center,
      width: math.max(projected.width, touchTargetMin),
      height: math.max(projected.height, touchTargetMin),
    );
    if (!padded.contains(pointer)) continue;
    if (paddedHit == null) {
      paddedHit = node;
    } else {
      ambiguous = true;
    }
  }
  return ambiguous ? null : paddedHit;
}
