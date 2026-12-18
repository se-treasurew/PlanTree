part of 'canvas_layout_service.dart';

/// Orthogonal branches for very wide, aligned sibling groups only.
final class CanvasSegment {
  const CanvasSegment(
    this.x1,
    this.y1,
    this.x2,
    this.y2, {
    this.terminal = false,
  });
  final double x1, y1, x2, y2;
  final bool terminal;
}

/// Thousands of curves with a common origin can all cross the same viewport.
/// Route aligned siblings along one shared rail and binary-search their tips.
/// The original edges remain intact for the map, filters and business actions.
final class _SharedBranches {
  _SharedBranches(this.parent, this.column, this.rail, this.tips);

  static const minimum = 64;
  final CanvasCard parent;
  final bool column;
  final double rail;
  final List<({String id, double along, double end})> tips;

  static List<CanvasCard> _aligned(
    List<CanvasCard> cards, {
    required bool column,
  }) {
    double axis(CanvasCard card) => column ? card.x : card.y;
    final counts = <double, int>{};
    var max = 0;
    var best = axis(cards.first);
    for (final card in cards) {
      final value = axis(card);
      final count = counts[value] = (counts[value] ?? 0) + 1;
      if (count > max) {
        max = count;
        best = value;
      }
    }
    if (max < minimum) return const [];
    if (max == cards.length) return cards;
    return [
      for (final card in cards)
        if (axis(card) == best) card,
    ];
  }

  static _SharedBranches? tryGroup(
    CanvasCard parent,
    List<TreeGraphEdgeLayout> edges,
    Map<String, CanvasCard> byId,
  ) {
    final all = [for (final edge in edges) byId[edge.toTaskId]!];
    var children = _aligned(all, column: true);
    final column = children.isNotEmpty;
    if (!column) children = _aligned(all, column: false);
    if (children.isEmpty) return null;
    final first = children.first;
    double start(CanvasCard n) => column ? n.x : n.y;
    double end(CanvasCard n) => start(n) + (column ? n.width : n.height);
    final after = start(first) > start(parent);
    final double rail;
    if (after && start(first) > end(parent)) {
      rail = (end(parent) + start(first)) / 2;
    } else if (!after && end(first) < start(parent)) {
      rail = (end(first) + start(parent)) / 2;
    } else if (column &&
        after &&
        children.every((n) => n.y >= parent.y + parent.height)) {
      // Compact phone tree. Its branches start below the parent.
      rail = (parent.x + first.x) / 2;
    } else {
      return null;
    }
    final tips = [
      for (final n in children)
        (
          id: n.node.nodeId,
          along: column ? n.y + n.height / 2 : n.x + n.width / 2,
          end: after ? start(n) : end(n),
        ),
    ]..sort((a, b) => a.along.compareTo(b.along));
    return _SharedBranches(parent, column, rail, tips);
  }

  void appendVisible(
    List<CanvasSegment> out,
    CanvasBounds area,
    Map<String, CanvasCard> moving,
  ) {
    var first = 0;
    var last = tips.length - 1;
    while (first <= last && moving.containsKey(tips[first].id)) {
      first++;
    }
    while (last >= first && moving.containsKey(tips[last].id)) {
      last--;
    }
    if (first > last) return;
    final lo = column ? area.top : area.left;
    final hi = column ? area.bottom : area.right;
    final near = column ? area.left : area.top;
    final far = column ? area.right : area.bottom;
    final p = moving[parent.node.nodeId] ?? parent;
    final start = column ? p.x : p.y;
    final end = start + (column ? p.width : p.height);
    final top = column ? p.y : p.x;
    final bottom = top + (column ? p.height : p.width);
    final side = rail.clamp(start, end);
    final middle = side != rail
        ? (top + bottom) / 2
        : (tips[first].along < top ? top : bottom);
    void line(double a, double b, double c, double d, {bool tip = false}) {
      if (math.max(a, c) < near ||
          math.min(a, c) > far ||
          math.max(b, d) < lo ||
          math.min(b, d) > hi) {
        return;
      }
      out.add(
        column
            ? CanvasSegment(a, b, c, d, terminal: tip)
            : CanvasSegment(b, a, d, c, terminal: tip),
      );
    }

    if (side != rail) line(side, middle, rail, middle);
    line(
      rail,
      math.min(middle, tips[first].along),
      rail,
      math.max(middle, tips[last].along),
    );
    var endIndex = last + 1;
    while (first < endIndex) {
      final mid = (first + endIndex) ~/ 2;
      if (tips[mid].along < lo) {
        first = mid + 1;
      } else {
        endIndex = mid;
      }
    }
    for (var i = first; i <= last && tips[i].along <= hi; i++) {
      final t = tips[i];
      if (!moving.containsKey(t.id)) {
        line(rail, t.along, t.end, t.along, tip: true);
      }
    }
  }
}
