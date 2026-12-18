part of 'canvas_layout_service.dart';

/// Inclusive tests keep zero-width lines and subpixel edges at a viewport
/// boundary. Precise card hits (right and bottom exclusive) happen afterwards.
final class CanvasBounds {
  const CanvasBounds(this.left, this.top, this.right, this.bottom);

  factory CanvasBounds.card(CanvasCard card) =>
      CanvasBounds(card.x, card.y, card.x + card.width, card.y + card.height);

  factory CanvasBounds.edge(TreeGraphEdgeLayout e) => CanvasBounds(
    math.min(e.fromX, e.toX),
    math.min(e.fromY, e.toY),
    math.max(e.fromX, e.toX),
    math.max(e.fromY, e.toY),
  );

  final double left;
  final double top;
  final double right;
  final double bottom;

  bool intersects(CanvasBounds other) =>
      left <= other.right &&
      top <= other.bottom &&
      right >= other.left &&
      bottom >= other.top;

  CanvasBounds inflate(double pad) =>
      CanvasBounds(left - pad, top - pad, right + pad, bottom + pad);

  CanvasBounds _union(CanvasBounds b) => CanvasBounds(
    math.min(left, b.left),
    math.min(top, b.top),
    math.max(right, b.right),
    math.max(bottom, b.bottom),
  );
}

/// Packed bounding boxes. Subdivide along the wider axis of this group,
/// independent of coordinate magnitude or gaps between free placements.
/// Leaves keep their source indices so overlapping cards retain their z-order.
final class _SpatialIndex<T> {
  _SpatialIndex(this._items, CanvasBounds Function(T) bounds)
    : _boxes = _items.map(bounds).toList(growable: false) {
    _order = List.generate(_items.length, (i) => i, growable: false);
    if (_items.isNotEmpty) _root = _pack(0, _order.length);
  }

  final List<T> _items;
  final List<CanvasBounds> _boxes;
  late final List<int> _order;
  _Block? _root;
  static const _capacity = 16;

  _Block _pack(int start, int end) {
    var area = _boxes[_order[start]];
    for (var i = start + 1; i < end; i++) {
      area = area._union(_boxes[_order[i]]);
    }
    if (end - start <= _capacity) return _Block(area, start, end, const []);
    final horizontal = area.right - area.left > area.bottom - area.top;
    double center(int i) {
      final rect = _boxes[i];
      return horizontal ? rect.left + rect.right : rect.top + rect.bottom;
    }

    final range = _order.sublist(start, end)
      ..sort((a, b) => center(a).compareTo(center(b)));
    _order.setRange(start, end, range);
    final step = ((end - start) / _capacity).ceil();
    return _Block(area, start, end, [
      for (var i = start; i < end; i += step) _pack(i, math.min(i + step, end)),
    ]);
  }

  List<T> query(CanvasBounds window, {bool ordered = false, int? limit}) {
    final matches = <int>[];
    void visit(_Block block) {
      if (matches.length == limit || !block.area.intersects(window)) return;
      if (block.children.isNotEmpty) {
        for (final child in block.children) {
          visit(child);
        }
        return;
      }
      for (var i = block.start; i < block.end; i++) {
        final index = _order[i];
        if (_boxes[index].intersects(window)) matches.add(index);
        if (matches.length == limit) return;
      }
    }

    if (_root case final root?) visit(root);
    if (ordered && matches.length > 1) matches.sort();
    return [for (final i in matches) _items[i]];
  }
}

final class _Block {
  const _Block(this.area, this.start, this.end, this.children);
  final CanvasBounds area;
  final int start;
  final int end;
  final List<_Block> children;
}
