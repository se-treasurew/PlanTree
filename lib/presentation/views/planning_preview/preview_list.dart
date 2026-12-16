part of 'preview_node.dart';

class PreviewList extends StatefulWidget {
  const PreviewList({
    super.key,
    required this.controller,
    required this.onOpen,
  });
  final PreviewController controller;
  final ValueChanged<TreeDisplayNode> onOpen;
  @override
  State<PreviewList> createState() => _PreviewListState();
}

class _PreviewListState extends State<PreviewList> {
  final _scroll = ScrollController();
  final _offsets = <TreePerspective, double>{};
  TreePerspective? _view;
  int _request = -1;
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final entries = controller.projection.rows(controller.folded);
    final extent = 64.0 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
    if (_request != controller.focusRequest) {
      _request = controller.focusRequest;
      final index = entries.indexWhere(
        (row) => row.node.nodeId == controller.selected?.nodeId,
      );
      final view = controller.perspective;
      final previous = _view;
      final switched = previous != null && previous != view;
      if (_scroll.hasClients && switched) {
        _offsets[previous] = _scroll.offset;
      }
      _view = view;
      final request = _request;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients || request != _request) return;
        final pos = _scroll.position;
        final start = index * extent;
        final restored = switched ? (_offsets[view] ?? 0.0) : pos.pixels;
        final target = index < 0
            ? switched
                  ? restored
                  : 0.0
            : start < restored ||
                  start + extent > restored + pos.viewportDimension
            ? start - pos.viewportDimension / 2 + extent / 2
            : restored;
        final next = target.clamp(0.0, pos.maxScrollExtent).toDouble();
        if (next != pos.pixels) _scroll.jumpTo(next);
      });
    }
    return ColoredBox(
      color: context.tokens.bgSurface,
      child: ListView.builder(
        controller: _scroll,
        itemCount: entries.length,
        itemExtent: extent,
        itemBuilder: (context, index) {
          final row = entries[index];
          final step = MediaQuery.sizeOf(context).width < 520 ? 16.0 : 28.0;
          return Padding(
            padding: EdgeInsets.only(left: row.depth * step),
            child: PreviewNode(
              node: row.node,
              controller: controller,
              row: true,
              onOpen: () => widget.onOpen(row.node),
            ),
          );
        },
      ),
    );
  }
}

class PreviewSelectionBar extends StatelessWidget {
  const PreviewSelectionBar({
    super.key,
    required this.current,
    required this.onOpen,
  });
  final TreeDisplayNode current;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.bgSurface,
      child: ListTile(
        key: const ValueKey('selected-node'),
        leading: Icon(
          current.record == null ? Icons.tune : Icons.history,
          color: t.accentPrimary,
        ),
        title: Text(
          current.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: Text(
          current.record != null
              ? '历史安排 · ${current.period}'
              : current.task != null && current.task!.deferCount > 0
              ? '${current.period} · 顺延 ${current.task!.deferCount} 次'
              : current.period ?? '查看详情',
          style: AppTheme.tabular(Theme.of(context).textTheme.bodySmall!),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.expand_less),
        onTap: onOpen,
      ),
    );
  }
}
