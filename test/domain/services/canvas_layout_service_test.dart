import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/canvas_board.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/services/canvas_layout_service.dart';
import 'package:plantree/domain/services/tree_graph_layout_service.dart';

void main() {
  const service = CanvasLayoutService();
  final parent = TreeDisplayNode(
    nodeId: 'goal:a',
    kind: DisplayKind.goal,
    title: 'A',
    children: [
      TreeDisplayNode(nodeId: 'task:b', kind: DisplayKind.task, title: 'B'),
      TreeDisplayNode(nodeId: 'task:c', kind: DisplayKind.task, title: 'C'),
    ],
  );
  final tree = TreeProjection([parent]);
  final base = service.automatic(tree, {}, TreeGraphOrientation.horizontal);
  final seed = service.missing(base, {});

  test('grid uses the grabbed world corner and preserves group offsets', () {
    const original = {
      'a': (x: -3.25, y: 10.5, locked: false),
      'b': (x: 201.75, y: 99.5, locked: false),
      'pinned': (x: 300.0, y: 200.0, locked: true),
    };
    final anchor = original['a']!;
    const move = CanvasMove({'b', 'a', 'pinned'}, -15.5, 12.5);
    final result = service.snap(move, anchor).apply(original);
    expect(result['a'], (x: -16.0, y: 16.0, locked: false));
    expect(result['b'], (x: 189.0, y: 105.0, locked: false));
    expect(result.containsKey('pinned'), isFalse);
    const still = CanvasMove({'a'}, 0, 0);
    expect(service.snap(still, anchor), same(still));
  });

  test('all six alignments use selection bounds while respecting locks', () {
    const points = {
      'a': (x: -200.0, y: -110.0, locked: true),
      'b': (x: 35.0, y: 99.5, locked: false),
      'c': (x: 205.0, y: 210.0, locked: false),
    };
    const targets = [-200.0, 2.5, 205.0, -110.0, 50.0, 210.0];
    for (final axis in CanvasAlignment.values) {
      final changes = service.align(points, axis);
      expect(changes.containsKey('a'), isFalse);
      final result = {...points, ...changes};
      for (final id in ['b', 'c']) {
        final p = result[id]!;
        expect(p.x, axis.onX ? targets[axis.index] : points[id]!.x);
        expect(p.y, axis.onX ? points[id]!.y : targets[axis.index]);
      }
    }
    expect(service.align({'a': points['a']!}, CanvasAlignment.left), isEmpty);
    expect(
      service.align({
        'b': points['b']!,
        'c': points['b']!,
      }, CanvasAlignment.top),
      isEmpty,
    );
  });

  test(
    'overlap warning includes other moved cards and excludes touching edges',
    () {
      const p = (x: -192.0, y: -60.0, locked: true);
      const q = (x: -0.5, y: -0.5, locked: false);
      const edge = (x: 0.0, y: -60.0, locked: false);
      expect(service.wouldOverlap([p], [q]), isTrue);
      expect(service.wouldOverlap([], [q, p]), isTrue);
      expect(service.wouldOverlap([p], [edge]), isFalse);
      expect(service.wouldOverlap([q, p], []), isFalse);
    },
  );

  test('portrait anchors preserve row order and connectors clear siblings', () {
    final rows = service.automatic(
      tree,
      {},
      TreeGraphOrientation.horizontal,
      compactWidth: 390,
    );
    final anchors = service.missing(rows, {});
    final narrow = service.frame(rows, anchors, 1.5);
    final wide = service.frame(base, anchors, 1.5);
    final cards = narrow.layout.nodes;
    expect(cards.map((n) => n.node.nodeId), ['goal:a', 'task:b', 'task:c']);
    for (final card in cards) {
      final rotated = wide.layout.nodes.singleWhere(
        (n) => n.node.nodeId == card.node.nodeId,
      );
      expect((rotated.x, rotated.y), (card.x, card.y));
      expect((rotated.width, rotated.height), (card.width, card.height));
    }
    expect(cards[2].y, greaterThan(cards[1].y + cards[1].height));
    final edge = narrow.layout.edges.last;
    expect(edge.elbow, isTrue);
    expect(edge.fromX, lessThan(cards[1].x));
    expect(edge.toX, cards[2].x);
    final shifted = service.preview(
      narrow.layout,
      const CanvasMove({'goal:a'}, 70, 0),
      1.5,
    );
    final right = shifted.edges.last;
    expect(right.elbow, isTrue);
    expect(right.fromX, greaterThan(cards[1].x + cards[1].width));
    expect(right.toX, cards[2].x + cards[2].width);
    final preview = service.preview(
      narrow.layout,
      const CanvasMove({'task:c'}, 240, 0),
      1.5,
    );
    expect(preview.edges.last.elbow, isFalse);
    expect(preview.nodes.last.width, cards[2].width);
    expect(preview.nodes.last.x - cards[2].x, 360);
  });

  test('a parent moves alone and port directions follow the cards', () {
    final changes = const CanvasMove({'goal:a'}, 300, 200).apply(seed);
    expect(changes.keys, ['goal:a']);
    final frame = service.frame(base, {...seed, ...changes}, 1.5);
    final child = frame.layout.nodes.firstWhere(
      (p) => p.node.nodeId == 'task:b',
    );
    expect(child.x - frame.originX, seed['task:b']!.x * 1.5);
    expect(child.y - frame.originY, seed['task:b']!.y * 1.5);
    final edge = frame.layout.edges.first;
    expect(edge.orientation, TreeGraphOrientation.vertical);
    expect(edge.fromY, greaterThan(edge.toY));
    expect(edge.toY, child.y + child.height);
  });

  test('negative positions keep the same world coordinates after rebasing', () {
    const move = CanvasMove({'task:b', 'task:c'}, -800.25, -150.5);
    final first = service.frame(base, seed, 1.2);
    final preview = service.preview(first.layout, move, 1.2);
    final saved = service.frame(base, {...seed, ...move.apply(seed)}, 1.2);
    for (final n in saved.layout.nodes) {
      final dragged = preview.nodes.firstWhere(
        (p) => p.node.nodeId == n.node.nodeId,
      );
      expect(n.x, greaterThanOrEqualTo(0));
      expect(n.y, greaterThanOrEqualTo(0));
      expect(n.x - saved.originX, closeTo(dragged.x - first.originX, .001));
      expect(n.y - saved.originY, closeTo(dragged.y - first.originY, .001));
    }
    expect(
      saved.layout.edges.first.fromX,
      greaterThan(saved.layout.edges.first.toX),
    );
  });

  test('hidden and locked positions are reserved for newly visible cards', () {
    final old = seed['task:b']!;
    final saved = {'folded': (x: old.x, y: old.y, locked: true)};
    final added = service.missing(base, saved);
    expect(added['task:b']!.y, greaterThan(old.y));
    expect(added['task:c']!.y, greaterThan(added['task:b']!.y));
    final update = const CanvasMove(
      {'folded', 'task:b'},
      5,
      10,
    ).apply({...saved, ...added});
    expect(update.keys, ['task:b']);
    expect(service.missing(base, {...saved, ...added}), isEmpty);
  });

  test('invalid months and non-finite positions are rejected', () {
    for (final key in ['time:2027-13', 'time:', 'goals']) {
      expect(
        () => CanvasBoard(key: key),
        throwsA(isA<DomainValidationException>()),
      );
    }
    for (final x in [double.nan, double.infinity, -10000001.0]) {
      expect(
        () => CanvasBoard(
          key: 'goal',
          positions: {'a': (x: x, y: 0.0, locked: false)},
        ),
        throwsA(isA<DomainValidationException>()),
      );
    }
  });
}
