import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import 'preview_controller.dart';
import 'preview_label.dart';

class PreviewNode extends StatelessWidget {
  const PreviewNode({
    super.key,
    required this.node,
    required this.controller,
    required this.onOpen,
    this.row = false,
  });
  final TreeDisplayNode node;
  final PreviewController controller;
  final VoidCallback onOpen;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final info = PreviewLabel.forNode(node, controller.data.today, t);
    final selected = controller.selected?.nodeId == node.nodeId;
    final historical = node.record != null;
    final container =
        node.kind == DisplayKind.period ||
        node.kind == DisplayKind.independent ||
        node.kind == DisplayKind.archive;
    final folded = controller.folded.contains(node.nodeId);
    final background = selected
        ? t.bgSelected
        : historical || container
        ? t.bgCanvas
        : t.bgSurface;
    final heading = node.kind == DisplayKind.goal;
    final style = Theme.of(context).textTheme.bodySmall!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        border: row && !selected
            ? Border(
                bottom: BorderSide(color: t.borderSubtle, width: t.borderWidth),
              )
            : Border.all(
                color: selected
                    ? t.accentPrimary
                    : heading
                    ? t.accentPrimary.withValues(alpha: .55)
                    : t.borderStrong,
                width: t.borderWidth,
              ),
        borderRadius: row && !selected
            ? null
            : BorderRadius.circular(t.radiusMd),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              selected: selected,
              button: true,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: ValueKey('open-${node.nodeId}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpen,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: t.space3,
                      right: node.children.isEmpty ? t.space2 : 0,
                    ),
                    child: Row(
                      children: [
                        Icon(info.icon, size: 17, color: info.color),
                        SizedBox(width: t.space2),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                node.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.tabular(
                                  style.copyWith(
                                    fontSize: 14,
                                    color: selected
                                        ? t.accentPrimary
                                        : historical
                                        ? t.textSecondary
                                        : t.textPrimary,
                                    fontWeight: heading || selected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                              SizedBox(height: t.space1),
                              Text(
                                info.caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.tabular(
                                  style.copyWith(
                                    fontSize: 11,
                                    color: info.color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (node.children.isNotEmpty)
            IconButton(
              key: ValueKey('fold-${node.nodeId}'),
              tooltip: folded ? '展开分支' : '折叠分支',
              iconSize: 18,
              color: t.textSecondary,
              onPressed: () => controller.toggleFold(node),
              icon: Icon(folded ? Icons.chevron_right : Icons.expand_more),
            ),
        ],
      ),
    );
  }
}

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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final pos = _scroll.position;
        final start = index * extent;
        if (index < 0 ||
            start < pos.pixels ||
            start + extent > pos.pixels + pos.viewportDimension) {
          _scroll.jumpTo(
            (start - pos.viewportDimension / 2 + extent / 2)
                .clamp(0, pos.maxScrollExtent)
                .toDouble(),
          );
        }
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
