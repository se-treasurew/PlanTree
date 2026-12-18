import 'dart:math' as math;

import '../models/layout_tree_node.dart';
import '../models/task_tree_node.dart';

/// Visual layout direction for the interactive goal tree graph.
enum TreeGraphOrientation {
  /// Left-to-right mind-map style (`YEAR -> MONTH -> WEEK -> DAY`).
  horizontal('横向树'),

  /// Top-to-bottom classic org/tree chart.
  vertical('纵向树');

  const TreeGraphOrientation(this.label);

  final String label;
}

/// Positioned node rectangle produced by [ForestLayoutService<T>].
class ForestNodeLayout<T> {
  const ForestNodeLayout({
    required this.node,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.depth,
    required this.hasChildren,
    required this.isCollapsed,
    required this.hiddenDescendantCount,
  });

  final T node;
  final double x;
  final double y;
  final double width;
  final double height;
  final int depth;
  final bool hasChildren;
  final bool isCollapsed;
  final int hiddenDescendantCount;
}

/// Directed connector edge between a parent node port and a visible child port.
class TreeGraphEdgeLayout {
  const TreeGraphEdgeLayout({
    required this.fromTaskId,
    required this.toTaskId,
    required this.fromX,
    required this.fromY,
    required this.toX,
    required this.toY,
    this.orientation,
    this.elbow = false,
  });

  final String fromTaskId;
  final String toTaskId;
  final double fromX;
  final double fromY;
  final double toX;
  final double toY;

  /// A manually positioned branch may turn independently of the forest.
  final TreeGraphOrientation? orientation;

  /// Connect an upper card's bottom edge to the side of an indented child.
  final bool elbow;
}

/// Complete computed coordinates and canvas extents for a forest of trees.
class ForestLayout<T> {
  const ForestLayout({
    required this.nodes,
    required this.edges,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.orientation,
  });

  final List<ForestNodeLayout<T>> nodes;
  final List<TreeGraphEdgeLayout> edges;
  final double canvasWidth;
  final double canvasHeight;
  final TreeGraphOrientation orientation;
}

/// Pure-Dart deterministic recursive subtree layout engine.
///
/// Guarantees zero node overlaps across arbitrarily deep multi-root forests in
/// both horizontal (left-to-right) and vertical (top-to-bottom) orientations,
/// while accurately honoring collapsed subtrees and reporting hidden descendant
/// counts.
class ForestLayoutService<T extends LayoutTreeNode<T>> {
  const ForestLayoutService({
    this.nodeWidth = 228.0,
    this.nodeHeight = 68.0,
    this.horizontalLevelGap = 56.0,
    this.horizontalSiblingGap = 14.0,
    this.horizontalTreeGap = 32.0,
    this.verticalLevelGap = 52.0,
    this.verticalSiblingGap = 18.0,
    this.verticalTreeGap = 40.0,
    this.canvasPadding = 32.0,
    this.horizontalColumn,
    this.minimumCanvasWidth = 0,
  });

  final double nodeWidth;
  final double nodeHeight;
  final double horizontalLevelGap;
  final double horizontalSiblingGap;
  final double horizontalTreeGap;
  final double verticalLevelGap;
  final double verticalSiblingGap;
  final double verticalTreeGap;
  final double canvasPadding;

  /// Optional semantic columns keep independent and cross-level tasks
  /// aligned with their peers without introducing fake parent nodes.
  final int Function(T node)? horizontalColumn;
  final double minimumCanvasWidth;

  ForestLayout<T> layoutForest({
    required List<T> forest,
    required Set<String> collapsedNodeIds,
    TreeGraphOrientation orientation = TreeGraphOrientation.horizontal,
  }) {
    if (forest.isEmpty) {
      return ForestLayout<T>(
        nodes: List<ForestNodeLayout<T>>.empty(),
        edges: const <TreeGraphEdgeLayout>[],
        canvasWidth: math.max(minimumCanvasWidth, canvasPadding * 2),
        canvasHeight: canvasPadding * 2,
        orientation: orientation,
      );
    }

    final List<ForestNodeLayout<T>> nodes = <ForestNodeLayout<T>>[];
    final List<TreeGraphEdgeLayout> edges = <TreeGraphEdgeLayout>[];

    final bool isHorizontal = orientation == TreeGraphOrientation.horizontal;
    final double treeGap = isHorizontal ? horizontalTreeGap : verticalTreeGap;

    double cursor = canvasPadding;
    double maxRight = canvasPadding;
    double maxBottom = canvasPadding;

    for (int i = 0; i < forest.length; i++) {
      final _MeasuredSubtree<T> measured = _measure(
        forest[i],
        collapsedNodeIds: collapsedNodeIds,
        isHorizontal: isHorizontal,
      );

      final _PlacedNode<T> rootPlaced = _place(
        measured,
        depth: 0,
        breadthStart: cursor,
        isHorizontal: isHorizontal,
        nodes: nodes,
        edges: edges,
      );

      // Keep cursor advancing strictly past this root's full subtree breadth.
      cursor = rootPlaced.breadthEnd + treeGap;
    }

    for (final ForestNodeLayout<T> node in nodes) {
      maxRight = math.max(maxRight, node.x + node.width);
      maxBottom = math.max(maxBottom, node.y + node.height);
    }

    return ForestLayout<T>(
      nodes: List<ForestNodeLayout<T>>.unmodifiable(nodes),
      edges: List<TreeGraphEdgeLayout>.unmodifiable(edges),
      canvasWidth: math.max(minimumCanvasWidth, maxRight + canvasPadding),
      canvasHeight: maxBottom + canvasPadding,
      orientation: orientation,
    );
  }

  /// Collects all display IDs in [forest] that currently have at least one child.
  Set<String> collectExpandableIds(List<T> forest) {
    final Set<String> ids = <String>{};
    void visit(T node) {
      if (node.children.isNotEmpty) {
        ids.add(node.nodeId);
        for (final T child in node.children) {
          visit(child);
        }
      }
    }

    for (final T root in forest) {
      visit(root);
    }
    return ids;
  }

  _MeasuredSubtree<T> _measure(
    T node, {
    required Set<String> collapsedNodeIds,
    required bool isHorizontal,
  }) {
    final bool hasChildren = node.children.isNotEmpty;
    final bool isCollapsed =
        hasChildren && collapsedNodeIds.contains(node.nodeId);

    final double nodeBreadth = isHorizontal ? nodeHeight : nodeWidth;
    final double siblingGap = isHorizontal
        ? horizontalSiblingGap
        : verticalSiblingGap;

    if (!hasChildren || isCollapsed) {
      return _MeasuredSubtree<T>(
        node: node,
        hasChildren: hasChildren,
        isCollapsed: isCollapsed,
        hiddenDescendantCount: isCollapsed ? _countTotalDescendants(node) : 0,
        visibleChildren: <_MeasuredSubtree<T>>[],
        breadthSpan: nodeBreadth,
      );
    }

    final List<_MeasuredSubtree<T>> measuredChildren = <_MeasuredSubtree<T>>[
      for (final T child in node.children)
        _measure(
          child,
          collapsedNodeIds: collapsedNodeIds,
          isHorizontal: isHorizontal,
        ),
    ];

    double childrenSpan = 0;
    for (int i = 0; i < measuredChildren.length; i++) {
      childrenSpan += measuredChildren[i].breadthSpan;
      if (i > 0) {
        childrenSpan += siblingGap;
      }
    }

    return _MeasuredSubtree<T>(
      node: node,
      hasChildren: true,
      isCollapsed: false,
      hiddenDescendantCount: 0,
      visibleChildren: measuredChildren,
      breadthSpan: math.max(nodeBreadth, childrenSpan),
    );
  }

  _PlacedNode<T> _place(
    _MeasuredSubtree<T> measured, {
    required int depth,
    required double breadthStart,
    required bool isHorizontal,
    required List<ForestNodeLayout<T>> nodes,
    required List<TreeGraphEdgeLayout> edges,
  }) {
    final double nodeBreadth = isHorizontal ? nodeHeight : nodeWidth;
    final double levelStep = isHorizontal
        ? (nodeWidth + horizontalLevelGap)
        : (nodeHeight + verticalLevelGap);
    final double siblingGap = isHorizontal
        ? horizontalSiblingGap
        : verticalSiblingGap;

    final column = isHorizontal ? horizontalColumn?.call(measured.node) : null;
    final double depthCoord = canvasPadding + ((column ?? depth) * levelStep);

    final List<_PlacedNode<T>> placedChildren = <_PlacedNode<T>>[];
    if (measured.visibleChildren.isNotEmpty) {
      double childrenTotal = 0;
      for (int i = 0; i < measured.visibleChildren.length; i++) {
        childrenTotal += measured.visibleChildren[i].breadthSpan;
        if (i > 0) {
          childrenTotal += siblingGap;
        }
      }
      double childCursor =
          breadthStart + ((measured.breadthSpan - childrenTotal) / 2.0);
      for (final _MeasuredSubtree<T> child in measured.visibleChildren) {
        final _PlacedNode<T> placed = _place(
          child,
          depth: depth + 1,
          breadthStart: childCursor,
          isHorizontal: isHorizontal,
          nodes: nodes,
          edges: edges,
        );
        placedChildren.add(placed);
        childCursor += child.breadthSpan + siblingGap;
      }
    }

    final double centerBreadth;
    if (placedChildren.isEmpty) {
      centerBreadth = breadthStart + (measured.breadthSpan / 2.0);
    } else {
      centerBreadth =
          (placedChildren.first.centerBreadth +
              placedChildren.last.centerBreadth) /
          2.0;
    }

    final double breadthPos = centerBreadth - (nodeBreadth / 2.0);
    final double x = isHorizontal ? depthCoord : breadthPos;
    final double y = isHorizontal ? breadthPos : depthCoord;

    final ForestNodeLayout<T> layout = ForestNodeLayout<T>(
      node: measured.node,
      x: x,
      y: y,
      width: nodeWidth,
      height: nodeHeight,
      depth: depth,
      hasChildren: measured.hasChildren,
      isCollapsed: measured.isCollapsed,
      hiddenDescendantCount: measured.hiddenDescendantCount,
    );
    nodes.add(layout);

    for (final _PlacedNode<T> child in placedChildren) {
      if (isHorizontal) {
        edges.add(
          TreeGraphEdgeLayout(
            fromTaskId: measured.node.nodeId,
            toTaskId: child.layout.node.nodeId,
            fromX: x + nodeWidth,
            fromY: y + (nodeHeight / 2.0),
            toX: child.layout.x,
            toY: child.layout.y + (child.layout.height / 2.0),
          ),
        );
      } else {
        edges.add(
          TreeGraphEdgeLayout(
            fromTaskId: measured.node.nodeId,
            toTaskId: child.layout.node.nodeId,
            fromX: x + (nodeWidth / 2.0),
            fromY: y + nodeHeight,
            toX: child.layout.x + (child.layout.width / 2.0),
            toY: child.layout.y,
          ),
        );
      }
    }

    return _PlacedNode<T>(
      layout: layout,
      centerBreadth: centerBreadth,
      breadthEnd: breadthStart + measured.breadthSpan,
    );
  }

  int _countTotalDescendants(T node) {
    int count = 0;
    for (final T child in node.children) {
      count += 1 + _countTotalDescendants(child);
    }
    return count;
  }
}

class _MeasuredSubtree<T> {
  const _MeasuredSubtree({
    required this.node,
    required this.hasChildren,
    required this.isCollapsed,
    required this.hiddenDescendantCount,
    required this.visibleChildren,
    required this.breadthSpan,
  });

  final T node;
  final bool hasChildren;
  final bool isCollapsed;
  final int hiddenDescendantCount;
  final List<_MeasuredSubtree<T>> visibleChildren;
  final double breadthSpan;
}

class _PlacedNode<T> {
  const _PlacedNode({
    required this.layout,
    required this.centerBreadth,
    required this.breadthEnd,
  });

  final ForestNodeLayout<T> layout;
  final double centerBreadth;
  final double breadthEnd;
}

// Keep the task-only API for existing callers, with a common layout engine.
typedef TreeGraphNodeLayout = ForestNodeLayout<TaskTreeNode>;
typedef TreeGraphLayoutResult = ForestLayout<TaskTreeNode>;

class TreeGraphLayoutService extends ForestLayoutService<TaskTreeNode> {
  const TreeGraphLayoutService({
    super.nodeWidth,
    super.nodeHeight,
    super.horizontalLevelGap,
    super.horizontalSiblingGap,
    super.horizontalTreeGap,
    super.verticalLevelGap,
    super.verticalSiblingGap,
    super.verticalTreeGap,
    super.canvasPadding,
  });
}
