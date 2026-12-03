import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_tree_node.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import '../views/tree_review/tree_graph_edge_painter.dart';
import '../widgets/linear_surface_button.dart';
import 'mobile_goal_tree_graph_node.dart';

class MobileGoalTreeGraph extends StatefulWidget {
  const MobileGoalTreeGraph({
    super.key,
    required this.forest,
    required this.collapsedIds,
    required this.today,
    required this.onToggleCollapse,
  });

  final List<TaskTreeNode> forest;
  final Set<String> collapsedIds;
  final DateTime today;
  final ValueChanged<String> onToggleCollapse;

  @override
  State<MobileGoalTreeGraph> createState() => _MobileGoalTreeGraphState();
}

class _MobileGoalTreeGraphState extends State<MobileGoalTreeGraph> {
  static const TreeGraphLayoutService _layoutService = TreeGraphLayoutService(
    nodeWidth: 228,
    nodeHeight: 148,
    verticalLevelGap: 48,
    verticalSiblingGap: 16,
    verticalTreeGap: 32,
    canvasPadding: 24,
  );

  final TransformationController _controller = TransformationController();
  Size _viewportSize = Size.zero;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _zoom(double factor) {
    final double current = _controller.value.getMaxScaleOnAxis();
    final double next = (current * factor).clamp(0.65, 2.5);
    if (next == current || _viewportSize.isEmpty) return;
    final Offset focal = _viewportSize.center(Offset.zero);
    final double scale = next / current;
    final Matrix4 adjustment = Matrix4.identity();
    adjustment.setEntry(0, 0, scale);
    adjustment.setEntry(1, 1, scale);
    adjustment.setEntry(0, 3, focal.dx * (1 - scale));
    adjustment.setEntry(1, 3, focal.dy * (1 - scale));
    adjustment.multiply(_controller.value);
    _controller.value = adjustment;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TreeGraphLayoutResult layout = _layoutService.layoutForest(
      forest: widget.forest,
      collapsedNodeIds: widget.collapsedIds,
      orientation: TreeGraphOrientation.vertical,
    );
    return ColoredBox(
      key: const ValueKey<String>('mobile_tree_graph'),
      color: tokens.bgCanvas,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          _viewportSize = constraints.biggest;
          final double width = math.max(
            layout.canvasWidth,
            constraints.maxWidth,
          );
          final double height = math.max(
            layout.canvasHeight,
            constraints.maxHeight,
          );
          final double offsetX = (width - layout.canvasWidth) / 2;
          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _controller,
                  minScale: 0.65,
                  maxScale: 2.5,
                  boundaryMargin: const EdgeInsets.all(120),
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: Stack(
                      children: <Widget>[
                        Positioned.fill(
                          child: IgnorePointer(
                            child: Transform.translate(
                              offset: Offset(offsetX, 0),
                              child: CustomPaint(
                                painter: TreeGraphEdgePainter(
                                  edges: layout.edges,
                                  orientation: layout.orientation,
                                  tokens: tokens,
                                ),
                              ),
                            ),
                          ),
                        ),
                        for (final TreeGraphNodeLayout item in layout.nodes)
                          Positioned(
                            key: ValueKey<String>(
                              'mobile_graph_pos_${item.node.task.id}',
                            ),
                            left: item.x + offsetX,
                            top: item.y,
                            width: item.width,
                            height: item.height,
                            child: MobileGoalTreeGraphNode(
                              layout: item,
                              today: widget.today,
                              onToggleCollapse: () =>
                                  widget.onToggleCollapse(item.node.task.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: tokens.space3,
                bottom: tokens.space3,
                child: Container(
                  padding: EdgeInsets.all(tokens.space1),
                  decoration: BoxDecoration(
                    color: tokens.bgSurface,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    border: Border.all(
                      color: tokens.borderSubtle,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      LinearSurfaceButton(
                        key: const ValueKey<String>('mobile_tree_zoom_out'),
                        icon: Icons.remove,
                        tooltip: '缩小树形图',
                        compact: true,
                        touchTarget: true,
                        onTap: () => _zoom(1 / 1.2),
                      ),
                      SizedBox(width: tokens.space1),
                      LinearSurfaceButton(
                        key: const ValueKey<String>('mobile_tree_graph_reset'),
                        icon: Icons.center_focus_strong_outlined,
                        tooltip: '复位树形图',
                        compact: true,
                        touchTarget: true,
                        onTap: () => setState(
                          () => _controller.value = Matrix4.identity(),
                        ),
                      ),
                      SizedBox(width: tokens.space1),
                      LinearSurfaceButton(
                        key: const ValueKey<String>('mobile_tree_zoom_in'),
                        icon: Icons.add,
                        tooltip: '放大树形图',
                        compact: true,
                        touchTarget: true,
                        onTap: () => _zoom(1.2),
                      ),
                    ],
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
