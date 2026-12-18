part of 'canvas_layout_service.dart';

typedef CanvasCard = ForestNodeLayout<TreeDisplayNode>;
typedef CanvasSlice = ({
  List<CanvasCard> nodes,
  List<TreeGraphEdgeLayout> edges,
  List<CanvasSegment> segments,
});

/// One index per immutable, layer-filtered layout. Zoom and pan are queries.
/// No dependence on the backing database, task order or the camera matrix.
final class CanvasSceneIndex {
  CanvasSceneIndex(this.layout);

  final ForestLayout<TreeDisplayNode> layout;
  static const _service = CanvasLayoutService();
  late final _cards = _SpatialIndex(layout.nodes, CanvasBounds.card);
  late final _byId = {for (final n in layout.nodes) n.node.nodeId: n};
  late final _incoming = {for (final e in layout.edges) e.toTaskId: e};
  late final _routes = _route();
  late final _edges = _SpatialIndex(
    _routes.shared.isEmpty
        ? layout.edges
        : _routes.individual.values
              .expand((group) => group)
              .toList(growable: false),
    CanvasBounds.edge,
  );

  /// Keep outliers on their own curves when a previously aligned child moves.
  /// The incoming index still resolves the moved tip's original parent.
  ({
    Map<String, List<TreeGraphEdgeLayout>> individual,
    List<_SharedBranches> shared,
  })
  _route() {
    final individual = <String, List<TreeGraphEdgeLayout>>{};
    final shared = <_SharedBranches>[];
    for (final edge in layout.edges) {
      (individual[edge.fromTaskId] ??= []).add(edge);
    }
    for (final entry in individual.entries) {
      if (entry.value.length < _SharedBranches.minimum) continue;
      final group = _SharedBranches.tryGroup(
        _byId[entry.key]!,
        entry.value,
        _byId,
      );
      if (group == null) continue;
      shared.add(group);
      if (group.tips.length == entry.value.length) {
        entry.value.clear();
      } else {
        final bundled = {for (final tip in group.tips) tip.id};
        entry.value.removeWhere((e) => bundled.contains(e.toTaskId));
      }
    }
    return (individual: individual, shared: shared);
  }

  CanvasCard? card(String id) => _byId[id];
  TreeGraphEdgeLayout? incoming(String id) => _incoming[id];

  List<CanvasCard> cardsIn(CanvasBounds bounds) =>
      _cards.query(bounds, ordered: true);

  /// Sparse overviews keep all card affordances, even at minimum zoom.
  bool useMarkers(CanvasBounds window, double zoom) =>
      layout.nodes.length >= 96 &&
      layout.nodes.first.height * zoom < 9 &&
      _cards.query(window, limit: 64).length >= 64;

  /// Match the z-order of stacked widgets, including the raised selection.
  CanvasCard? hit(double x, double y, {Set<String> raised = const {}}) {
    CanvasCard? top;
    for (final n in cardsIn(CanvasBounds(x, y, x, y)).reversed) {
      if (x >= n.x + n.width || y >= n.y + n.height) continue;
      if (raised.contains(n.node.nodeId)) return n;
      top ??= n;
    }
    return top;
  }

  /// Keep the active gesture alive even if its card leaves the viewport.
  /// Resolve each changed branch once, even when both endpoints are moving.
  CanvasSlice visible(
    CanvasBounds window, {
    CanvasMove? move,
    double scale = 1,
  }) {
    final edgeArea = window.inflate(8);
    final nodes = cardsIn(window);
    final edges = _edges.query(edgeArea);
    final segments = <CanvasSegment>[];
    final moving = <String, CanvasCard>{};
    if (move != null && move.ids.isNotEmpty) {
      final incident = <TreeGraphEdgeLayout>{};
      for (final id in move.ids) {
        final n = _byId[id];
        if (n == null) continue;
        moving[id] = _service._translate(n, move, scale);
        if (_incoming[id] case final edge?) incident.add(edge);
        incident.addAll(_routes.individual[id] ?? const []);
      }
      nodes.removeWhere((n) => moving.containsKey(n.node.nodeId));
      nodes.addAll(moving.values);
      edges.removeWhere(incident.contains);
      for (final e in incident) {
        final edge = _service._connect(
          moving[e.fromTaskId] ?? _byId[e.fromTaskId]!,
          moving[e.toTaskId] ?? _byId[e.toTaskId]!,
        );
        if (CanvasBounds.edge(edge).intersects(edgeArea)) edges.add(edge);
      }
    }
    for (final bundle in _routes.shared) {
      bundle.appendVisible(segments, edgeArea, moving);
    }
    return (nodes: nodes, edges: edges, segments: segments);
  }
}
