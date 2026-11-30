import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_tree_node.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/task_context_menu.dart';
import 'tree_graph_edge_painter.dart';
import 'tree_graph_node_card.dart';

/// Interactive pan-and-zoom visual tree canvas rendering the attribution forest
/// as connected Linear cards with click-to-collapse subtrees.
class TreeGraphCanvas extends StatefulWidget {
  const TreeGraphCanvas({
    super.key,
    required this.forest,
    required this.collapsedIds,
    required this.orientation,
    required this.layoutService,
    required this.onToggleCollapse,
    required this.onExpandAll,
    required this.onCollapseAll,
    required this.buildMenuCallbacks,
  });

  final List<TaskTreeNode> forest;
  final Set<String> collapsedIds;
  final TreeGraphOrientation orientation;
  final TreeGraphLayoutService layoutService;
  final ValueChanged<String> onToggleCollapse;
  final VoidCallback onExpandAll;
  final VoidCallback onCollapseAll;
  final TaskContextMenuCallbacks Function(TreeGraphNodeLayout layout)
      buildMenuCallbacks;

  @override
  State<TreeGraphCanvas> createState() => _TreeGraphCanvasState();
}

class _TreeGraphCanvasState extends State<TreeGraphCanvas> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _zoomBy(double factor) {
    final double currentScale =
        _transformController.value.getMaxScaleOnAxis();
    final double targetScale = (currentScale * factor).clamp(0.45, 1.8);
    final double ratio = targetScale / currentScale;
    final Matrix4 next = _transformController.value.clone()
      ..scaleByDouble(ratio, ratio, ratio, 1.0);
    _transformController.value = next;
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TreeGraphLayoutResult layout = widget.layoutService.layoutForest(
      forest: widget.forest,
      collapsedNodeIds: widget.collapsedIds,
      orientation: widget.orientation,
    );

    return ColoredBox(
      key: const ValueKey<String>('tree_graph_canvas'),
      color: tokens.bgCanvas,
      child: LayoutBuilder(
        builder: (BuildContext _, BoxConstraints constraints) {
          final double width = math.max(
            layout.canvasWidth,
            constraints.maxWidth,
          );
          final double height = math.max(
            layout.canvasHeight,
            constraints.maxHeight,
          );

          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _transformController,
                  constrained: false,
                  boundaryMargin: const EdgeInsets.all(240),
                  minScale: 0.45,
                  maxScale: 1.8,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: Stack(
                      children: <Widget>[
                        Positioned.fill(
                          child: CustomPaint(
                            painter: TreeGraphEdgePainter(
                              edges: layout.edges,
                              orientation: layout.orientation,
                              tokens: tokens,
                            ),
                          ),
                        ),
                        for (final TreeGraphNodeLayout item in layout.nodes)
                          Positioned(
                            left: item.x,
                            top: item.y,
                            width: item.width,
                            height: item.height,
                            child: TreeGraphNodeCard(
                              layout: item,
                              onToggleCollapse: () =>
                                  widget.onToggleCollapse(item.node.task.id),
                              menuCallbacks: widget.buildMenuCallbacks(item),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: tokens.space4,
                bottom: tokens.space4,
                child: _CanvasControlsBar(
                  onExpandAll: widget.onExpandAll,
                  onCollapseAll: widget.onCollapseAll,
                  onZoomOut: () => _zoomBy(1 / 1.15),
                  onResetZoom: _resetZoom,
                  onZoomIn: () => _zoomBy(1.15),
                ),
              ),
              Positioned(
                left: tokens.space4,
                bottom: tokens.space4,
                child: IgnorePointer(
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.space2,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.bgSurface,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                      border: Border.all(
                        color: tokens.borderSubtle,
                        width: tokens.borderWidth,
                      ),
                    ),
                    child: Text(
                      '单击父节点展开/收缩 · 单击叶节点编辑 · 右键打开菜单 · 拖拽平移画布',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: tokens.textMuted,
                          ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CanvasControlsBar extends StatelessWidget {
  const _CanvasControlsBar({
    required this.onExpandAll,
    required this.onCollapseAll,
    required this.onZoomOut,
    required this.onResetZoom,
    required this.onZoomIn,
  });

  final VoidCallback onExpandAll;
  final VoidCallback onCollapseAll;
  final VoidCallback onZoomOut;
  final VoidCallback onResetZoom;
  final VoidCallback onZoomIn;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      padding: EdgeInsets.all(tokens.space1),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          LinearSurfaceButton(
            key: const ValueKey<String>('tree_expand_all'),
            label: '全展',
            compact: true,
            tooltip: '展开全部子树',
            onTap: onExpandAll,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: const ValueKey<String>('tree_collapse_all'),
            label: '全折',
            compact: true,
            tooltip: '折叠全部子树',
            onTap: onCollapseAll,
          ),
          SizedBox(width: tokens.space2),
          LinearSurfaceButton(
            icon: Icons.remove,
            compact: true,
            tooltip: '缩小',
            onTap: onZoomOut,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: const ValueKey<String>('tree_reset_zoom'),
            label: '100%',
            compact: true,
            tooltip: '重置视图位置与缩放',
            onTap: onResetZoom,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            icon: Icons.add,
            compact: true,
            tooltip: '放大',
            onTap: onZoomIn,
          ),
        ],
      ),
    );
  }
}
