import 'dart:math' as math;

import '../models/canvas_board.dart';
import '../models/planning_snapshot.dart';
import 'compact_tree_layout.dart';
import 'tree_graph_layout_service.dart';

typedef CanvasFrame = ({
  ForestLayout<TreeDisplayNode> layout,
  double originX,
  double originY,
});

/// A gesture is measured from the original pointer down, never by rounding
/// and accumulating per-frame movement. All members share the same delta.
final class CanvasMove {
  const CanvasMove(this.ids, this.dx, this.dy);
  final Set<String> ids;
  final double dx;
  final double dy;

  Map<String, CanvasPlacement> apply(Map<String, CanvasPlacement> source) => {
    for (final id in ids)
      if (source[id] case final p? when !p.locked)
        id: (x: p.x + dx, y: p.y + dy, locked: false),
  };
}

class CanvasLayoutService {
  const CanvasLayoutService();
  static const _width = 192.0;
  static const _height = 60.0;
  static const _padding = 16.0;

  ForestLayout<TreeDisplayNode> automatic(
    TreeProjection tree,
    Set<String> folded,
    TreeGraphOrientation orientation, {
    double scale = 1,
    double? compactWidth,
  }) {
    if (compactWidth != null) {
      return layoutCompactTree(
        tree,
        folded: folded,
        availableWidth: compactWidth,
        scale: scale,
      );
    }
    return ForestLayoutService<TreeDisplayNode>(
      nodeWidth: _width * scale,
      nodeHeight: _height * scale,
      horizontalLevelGap: 28,
      horizontalSiblingGap: 8,
      verticalLevelGap: 40,
      verticalSiblingGap: 16,
      canvasPadding: _padding,
    ).layoutForest(
      forest: tree.roots,
      collapsedNodeIds: folded,
      orientation: orientation,
    );
  }

  /// Use the automatic location for an unseen node if it is still available.
  /// Reserve folded and filtered cards too. A busy column gets a bounded
  /// search, then a fresh row instead of repeatedly scanning the whole board.
  Map<String, CanvasPlacement> missing(
    ForestLayout<TreeDisplayNode> initial,
    Map<String, CanvasPlacement> saved,
  ) {
    final added = <String, CanvasPlacement>{};
    final cells = <(int, int), List<CanvasPlacement>>{};
    var bottom = 0.0;
    const w = _width + 4;
    const h = _height + 4;
    void reserve(CanvasPlacement p) {
      final cell = ((p.x / w).floor(), (p.y / h).floor());
      (cells[cell] ??= []).add(p);
      bottom = math.max(bottom, p.y + _height + 8);
    }

    bool occupied(double x, double y) {
      final col = (x / w).floor();
      final row = (y / h).floor();
      for (var i = col - 1; i <= col + 1; i++) {
        for (var j = row - 1; j <= row + 1; j++) {
          final near = cells[(i, j)];
          if (near != null &&
              near.any((p) => (x - p.x).abs() < w && (y - p.y).abs() < h)) {
            return true;
          }
        }
      }
      return false;
    }

    if (saved.isNotEmpty) saved.values.forEach(reserve);
    for (final n in initial.nodes) {
      final id = n.node.nodeId;
      if (saved.containsKey(id)) continue;
      var y = n.y;
      if (saved.isNotEmpty) {
        for (var i = 0; occupied(n.x, y); i++) {
          y = i < 12 ? y + _height + 8 : bottom;
        }
      }
      final point = (x: n.x, y: y, locked: false);
      added[id] = point;
      if (saved.isNotEmpty) reserve(point);
    }
    return added;
  }

  /// Keep world coordinates independent of viewport, text scale and zoom.
  /// Translate to positive Stack coordinates only at the rendering boundary.
  CanvasFrame frame(
    ForestLayout<TreeDisplayNode> initial,
    Map<String, CanvasPlacement> positions,
    double scale,
  ) {
    var left = double.infinity;
    var top = double.infinity;
    for (final n in initial.nodes) {
      final p = positions[n.node.nodeId]!;
      left = math.min(left, p.x);
      top = math.min(top, p.y);
    }
    final originX = left.isFinite ? _padding - left * scale : 0.0;
    final originY = top.isFinite ? _padding - top * scale : 0.0;
    final nodes = <ForestNodeLayout<TreeDisplayNode>>[];
    var right = _padding;
    var bottom = _padding;
    for (final n in initial.nodes) {
      final p = positions[n.node.nodeId]!;
      final x = p.x * scale + originX;
      final y = p.y * scale + originY;
      final placed = _place(n, x, y, scale);
      right = math.max(right, x + placed.width);
      bottom = math.max(bottom, y + placed.height);
      nodes.add(placed);
    }
    return (
      originX: originX,
      originY: originY,
      layout: ForestLayout(
        nodes: nodes,
        edges: _edges(initial, nodes),
        canvasWidth: right + _padding,
        canvasHeight: bottom + _padding,
        orientation: initial.orientation,
      ),
    );
  }

  /// Preserve the old canvas origin during a drag, even across the top or
  /// left edge. The camera compensates once after the database commits.
  ForestLayout<TreeDisplayNode> preview(
    ForestLayout<TreeDisplayNode> frame,
    CanvasMove move,
    double scale,
  ) {
    final nodes = [
      for (final n in frame.nodes)
        if (!move.ids.contains(n.node.nodeId)) n,
      for (final n in frame.nodes)
        if (move.ids.contains(n.node.nodeId))
          _place(n, n.x + move.dx * scale, n.y + move.dy * scale, scale),
    ];
    return ForestLayout(
      nodes: nodes,
      edges: _edges(frame, nodes),
      canvasWidth: frame.canvasWidth,
      canvasHeight: frame.canvasHeight,
      orientation: frame.orientation,
    );
  }

  ForestNodeLayout<TreeDisplayNode> _place(
    ForestNodeLayout<TreeDisplayNode> n,
    double x,
    double y,
    double scale,
  ) => ForestNodeLayout(
    node: n.node,
    x: x,
    y: y,
    // The phone's compact rows supply initial anchors only. Freely placed
    // cards keep their size when rotating or reopening on a wider screen.
    width: _width * scale,
    height: _height * scale,
    depth: n.depth,
    hasChildren: n.hasChildren,
    isCollapsed: n.isCollapsed,
    hiddenDescendantCount: n.hiddenDescendantCount,
  );

  List<TreeGraphEdgeLayout> _edges(
    ForestLayout<TreeDisplayNode> initial,
    List<ForestNodeLayout<TreeDisplayNode>> nodes,
  ) {
    final byId = {for (final n in nodes) n.node.nodeId: n};
    return [
      for (final edge in initial.edges)
        _connect(byId[edge.fromTaskId]!, byId[edge.toTaskId]!),
    ];
  }

  TreeGraphEdgeLayout _connect(
    ForestNodeLayout<TreeDisplayNode> a,
    ForestNodeLayout<TreeDisplayNode> b,
  ) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    // An indented column needs a shared trunk alongside its siblings.
    // A centre-to-centre curve would run underneath the preceding cards.
    if (dy >= a.height && dx.abs() >= a.width / 16 && dx.abs() <= a.width / 2) {
      final side = dx > 0 ? 0.0 : a.width;
      return TreeGraphEdgeLayout(
        fromTaskId: a.node.nodeId,
        toTaskId: b.node.nodeId,
        fromX: a.x + side + dx / 2,
        fromY: a.y + a.height,
        toX: b.x + side,
        toY: b.y + b.height / 2,
        elbow: true,
      );
    }
    final horizontal =
        dx.abs() >= a.width && (dy.abs() < a.height || dx.abs() >= dy.abs());
    final sideX = horizontal ? dx.sign : 0.0;
    final sideY = horizontal ? 0.0 : dy.sign;
    return TreeGraphEdgeLayout(
      fromTaskId: a.node.nodeId,
      toTaskId: b.node.nodeId,
      fromX: a.x + a.width * (1 + sideX) / 2,
      fromY: a.y + a.height * (1 + sideY) / 2,
      toX: b.x + b.width * (1 - sideX) / 2,
      toY: b.y + b.height * (1 - sideY) / 2,
      orientation: horizontal
          ? TreeGraphOrientation.horizontal
          : TreeGraphOrientation.vertical,
    );
  }
}
