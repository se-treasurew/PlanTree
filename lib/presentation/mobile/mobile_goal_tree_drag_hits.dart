part of 'mobile_goal_tree_graph_scene.dart';

const double _kDetailedScaleThreshold = 0.72;
const double _kSemanticOverviewScale = 0.38;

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
  final bool compact = scale < _kDetailedScaleThreshold;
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

/// Forgiving tap hit-test in overview mode using a 48px minimum touch envelope
/// and picking the nearest node center when small nodes sit closely together.
TreeGraphNodeLayout? _treeOverviewTapHit({
  required TreeGraphLayoutResult layout,
  required MobileGoalTreeViewport viewport,
  required Offset pointer,
  required double touchTargetMin,
}) {
  final Offset scenePoint = viewport.sceneFromViewport(pointer);
  TreeGraphNodeLayout? nearest;
  double bestDistSq = double.infinity;
  for (final TreeGraphNodeLayout node in layout.nodes) {
    final Rect bounds = treeNodeBounds(node);
    if (bounds.contains(scenePoint)) return node;
    final Size projected = bounds.size * viewport.scale;
    final Rect screenBounds =
        viewport.viewportFromScene(bounds.topLeft) & projected;
    final Rect padded = Rect.fromCenter(
      center: screenBounds.center,
      width: math.max(projected.width, touchTargetMin),
      height: math.max(projected.height, touchTargetMin),
    );
    if (!padded.contains(pointer)) continue;
    final double distSq = (screenBounds.center - pointer).distanceSquared;
    if (distSq < bestDistSq) {
      bestDistSq = distSq;
      nearest = node;
    }
  }
  return nearest;
}

TreeGraphEdgeLayout? _buildPreviewEdge(
  TreeGraphLayoutResult layout,
  MobileGoalTreeViewport viewport,
  String sourceTaskId,
  TreeGraphNodeLayout? parent,
  Offset pointer,
) {
  if (parent == null) return null;
  final Rect parentRect = treeNodeBounds(parent);
  final Offset pointerScene = viewport.sceneFromViewport(pointer);
  final Offset from = layout.orientation == TreeGraphOrientation.horizontal
      ? parentRect.centerRight
      : parentRect.bottomCenter;
  return TreeGraphEdgeLayout(
    fromTaskId: parent.node.task.id,
    toTaskId: sourceTaskId,
    fromX: from.dx,
    fromY: from.dy,
    toX: pointerScene.dx,
    toY: pointerScene.dy,
  );
}
