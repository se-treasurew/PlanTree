import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/services/canvas_layout_service.dart';
import 'package:plantree/domain/services/tree_graph_layout_service.dart';

const _service = CanvasLayoutService();
TreeDisplayNode _node(String id, [List<TreeDisplayNode> children = const []]) =>
    TreeDisplayNode(
      nodeId: id,
      kind: DisplayKind.independent,
      title: id,
      children: children,
    );
CanvasCard _card(String id, double x, double y) => ForestNodeLayout(
  node: _node(id),
  x: x,
  y: y,
  width: 192,
  height: 60,
  depth: 1,
  hasChildren: false,
  isCollapsed: false,
  hiddenDescendantCount: 0,
);
ForestLayout<TreeDisplayNode> _layout(
  List<CanvasCard> nodes, [
  List<TreeGraphEdgeLayout> edges = const [],
]) => ForestLayout(
  nodes: nodes,
  edges: edges,
  canvasWidth: 1000,
  canvasHeight: 2000,
  orientation: TreeGraphOrientation.horizontal,
);
TreeProjection _tree(int count) => TreeProjection([
  _node('parent', List.generate(count, (i) => _node('n$i'))),
]);
List<double> _coords(TreeGraphEdgeLayout e) => [e.fromX, e.fromY, e.toX, e.toY];

void main() {
  test(
    'query matches a full scan for sparse, negative and overlapping positions',
    () {
      final random = math.Random(314);
      final nodes = [
        for (var i = 0; i < 2100; i++)
          _card(
            'item$i',
            random.nextDouble() * 8000 - 4000,
            random.nextDouble() * 8000 - 4000,
          ),
        _card('far', -1e9, 1e9),
      ];
      final index = CanvasSceneIndex(_layout(nodes));
      for (var i = 0; i < 70; i++) {
        final x = random.nextDouble() * 8000 - 4000;
        final y = random.nextDouble() * 8000 - 4000;
        final view = CanvasBounds(x, y, x + 280, y + 480);
        expect(
          index.cardsIn(view),
          nodes.where((n) => CanvasBounds.card(n).intersects(view)),
        );
      }
      expect(index.hit(-1e9, 1e9), same(nodes.last));
      expect(
        index.cardsIn(const CanvasBounds(-1e12, -1e12, 1e12, 1e12)),
        nodes,
      );
      expect(index.cardsIn(const CanvasBounds(1e8, 1e8, 1e9, 1e9)), isEmpty);
      expect(CanvasSceneIndex(_layout([])).hit(0, 0), isNull);
    },
  );

  test(
    'hit tests follow paint order, raised selection and exclusive far edges',
    () {
      final bottom = _card('under', 0, 0);
      final top = _card('over', 20, 20);
      final index = CanvasSceneIndex(_layout([bottom, top]));
      expect(index.hit(20, 20), same(top));
      expect(index.hit(20, 20, raised: {'under'}), same(bottom));
      expect(index.hit(192, 20, raised: {'under'}), same(top));
      expect(index.hit(20, 80), isNull);
      expect(index.hit(212, 40), isNull);
    },
  );

  test(
    'crossing connectors are retained even when both cards are offscreen',
    () {
      const edge = TreeGraphEdgeLayout(
        fromTaskId: 'a',
        toTaskId: 'b',
        fromX: -200,
        fromY: 30,
        toX: 500,
        toY: 30,
      );
      final layout = _layout([_card('a', -392, 0), _card('b', 500, 0)], [edge]);
      final index = CanvasSceneIndex(layout);
      const view = CanvasBounds(10, 10, 90, 90);
      expect(index.visible(view).nodes, isEmpty);
      expect(index.visible(view).edges, [edge]);
      expect(index.visible(const CanvasBounds(10, 50, 90, 100)).edges, isEmpty);
      expect(
        CanvasSceneIndex(_layout(layout.nodes)).visible(view).edges,
        isEmpty,
      );
    },
  );

  test('only incident branches change, with no duplicates or stale bounds', () {
    final base = _service.automatic(
      _tree(3),
      {},
      TreeGraphOrientation.horizontal,
    );
    final positions = _service.missing(base, {});
    final frame = _service.frame(base, positions, 1.25).layout;
    final index = CanvasSceneIndex(frame);
    const all = CanvasBounds(-5000, -5000, 5000, 5000);
    const move = CanvasMove({'n1', 'parent', 'removed'}, -540, 72);
    final part = index.visible(all, move: move, scale: 1.25);
    final full = _service.preview(frame, move, 1.25);
    expect(part.nodes.length, 4);
    expect(part.edges.length, 3);
    for (final expected in full.edges) {
      expect(
        _coords(part.edges.singleWhere((e) => e.toTaskId == expected.toTaskId)),
        _coords(expected),
      );
    }
    final fixed = frame.edges.firstWhere((e) => e.toTaskId == 'n2');
    final one = index.visible(all, move: const CanvasMove({'n1'}, -600, 0));
    expect(one.edges.singleWhere((e) => e.toTaskId == 'n2'), same(fixed));
    expect(index.visible(all).edges, unorderedEquals(frame.edges));
    expect(
      index
          .visible(const CanvasBounds(-900, -900, -800, -800), move: move)
          .nodes,
      hasLength(2),
    );
  });

  test('motion can bring a previously culled edge into the view', () {
    final tree = _tree(1);
    final layout = _service.automatic(
      tree,
      {},
      TreeGraphOrientation.horizontal,
    );
    final index = CanvasSceneIndex(layout);
    const area = CanvasBounds(700, 10, 740, 90);
    expect(index.visible(area).edges, isEmpty);
    final changed = index.visible(
      area,
      move: const CanvasMove({'n0'}, 1000, 0),
    );
    expect(changed.edges.single.toTaskId, 'n0');
    expect(changed.nodes.single.node.nodeId, 'n0');
    expect(index.visible(area).edges, isEmpty);
  });

  for (final axis in TreeGraphOrientation.values) {
    test('10,000 aligned siblings share a clipped rail on ${axis.name}', () {
      final layout = _service.automatic(_tree(10000), {}, axis);
      final index = CanvasSceneIndex(layout);
      final card = index.card('n5000')!;
      final view = CanvasBounds.card(card).inflate(80);
      final part = index.visible(view);
      expect(part.nodes, contains(card));
      expect(part.nodes.length, lessThan(10));
      expect(part.edges, isEmpty);
      expect(part.segments.length, lessThan(12));
      expect(part.segments.any((s) => s.terminal), isTrue);
      final moved = index.visible(
        view,
        move: const CanvasMove({'n5000'}, 15, 15),
      );
      expect(moved.edges.single.toTaskId, 'n5000');
      expect(
        moved.segments.where((s) => s.terminal).length,
        part.segments.where((s) => s.terminal).length - 1,
      );
      expect(layout.edges.length, 10000);
    });
  }

  test(
    'compact phone trunk spans offscreen tips and follows an endpoint move',
    () {
      final layout = _service.automatic(
        _tree(100),
        {},
        TreeGraphOrientation.horizontal,
        compactWidth: 360,
      );
      final index = CanvasSceneIndex(layout);
      final last = index.card('n99')!;
      final view = CanvasBounds.card(last).inflate(50);
      final before = index.visible(view);
      expect(
        before.segments.where((s) => !s.terminal).single.y2,
        last.y + last.height / 2,
      );
      final motion = index.visible(
        view,
        move: const CanvasMove({'n99'}, 60, 12),
      );
      expect(
        motion.segments.where((s) => !s.terminal).single.y2,
        lessThan(last.y),
      );
      expect(motion.edges.single.toTaskId, 'n99');
    },
  );

  test(
    'an outlier does not dissolve a rail or acquire a duplicate connector',
    () {
      final initial = _service.automatic(
        _tree(100),
        {},
        TreeGraphOrientation.horizontal,
      );
      final positions = _service.missing(initial, {});
      positions['n5'] = (x: 450, y: 55, locked: false);
      final frame = _service.frame(initial, positions, 1).layout;
      final index = CanvasSceneIndex(frame);
      const bounds = CanvasBounds(-10, -10, 10000, 10000);
      final view = index.visible(bounds);
      expect(view.segments.where((s) => s.terminal), hasLength(99));
      expect(view.edges.single.toTaskId, 'n5');
      final moved = index.visible(
        bounds,
        move: const CanvasMove({'parent', 'n5', 'n6'}, -10, 12),
      );
      expect(moved.segments.where((s) => s.terminal), hasLength(98));
      expect(moved.edges.map((e) => e.toTaskId), unorderedEquals(['n5', 'n6']));
    },
  );

  test('scattered children preserve the original curved edges', () {
    final initial = _service.automatic(
      _tree(100),
      {},
      TreeGraphOrientation.horizontal,
    );
    final positions = _service.missing(initial, {});
    for (var i = 0; i < 100; i++) {
      positions['n$i'] = (x: 450.0 + i, y: 55.0 + 64 * i, locked: false);
    }
    final frame = _service.frame(initial, positions, 1).layout;
    final view = CanvasSceneIndex(frame)
        .visible(const CanvasBounds(-10, -10, 10000, 10000));
    expect(view.segments, isEmpty);
    expect(view.edges, unorderedEquals(frame.edges));
  });

  test(
    'only dense, tiny cards use markers and density follows the viewport',
    () {
      final index = CanvasSceneIndex(
        _service.automatic(_tree(100), {}, TreeGraphOrientation.horizontal),
      );
      const all = CanvasBounds(-10, -10, 5000, 50000);
      expect(index.useMarkers(all, .04), isTrue);
      expect(index.useMarkers(all, .25), isFalse);
      expect(
        index.useMarkers(const CanvasBounds(30, 10, 1500, 400), .04),
        isFalse,
      );
      expect(CanvasSceneIndex(_layout([])).useMarkers(all, .025), isFalse);
    },
  );
}
