import 'dart:math' as math;

import '../models/planning_snapshot.dart';
import 'tree_graph_layout_service.dart';

/// Portrait tree with elbow connectors. Rows stay readable without shrinking
/// every branch to fit the deepest hierarchy into the device width.
ForestLayout<TreeDisplayNode> layoutCompactTree(
  TreeProjection tree, {
  required Set<String> folded,
  required double availableWidth,
  required double scale,
}) {
  final nodes = <ForestNodeLayout<TreeDisplayNode>>[];
  final edges = <TreeGraphEdgeLayout>[];
  final stack = <ForestNodeLayout<TreeDisplayNode>>[];
  const padding = 12.0;
  const indent = 20.0;
  final height = 56.0 * scale;
  var width = availableWidth;
  var y = padding;
  int descendants(TreeDisplayNode node) =>
      node.children.fold(0, (count, child) => count + 1 + descendants(child));
  for (final row in tree.rows(folded)) {
    final node = row.node;
    final x = padding + row.depth * indent;
    final w = math.max(204.0 * scale, availableWidth - padding - x);
    final closed = folded.contains(node.nodeId) && node.children.isNotEmpty;
    if (row.depth == 0 && nodes.isNotEmpty) y += 8;
    width = math.max(width, x + w + padding);
    stack.length = row.depth;
    if (stack.isNotEmpty) {
      final parent = stack.last;
      edges.add(
        TreeGraphEdgeLayout(
          fromTaskId: parent.node.nodeId,
          toTaskId: node.nodeId,
          fromX: parent.x + indent / 2,
          fromY: parent.y + height,
          toX: x,
          toY: y + height / 2,
        ),
      );
    }
    final rect = ForestNodeLayout(
      node: node,
      x: x,
      y: y,
      width: w,
      height: height,
      depth: row.depth,
      hasChildren: node.children.isNotEmpty,
      isCollapsed: closed,
      hiddenDescendantCount: closed ? descendants(node) : 0,
    );
    nodes.add(rect);
    stack.add(rect);
    y += height + 8;
  }
  return ForestLayout(
    nodes: List.unmodifiable(nodes),
    edges: List.unmodifiable(edges),
    canvasWidth: width,
    canvasHeight: y + padding,
    orientation: TreeGraphOrientation.vertical,
  );
}
