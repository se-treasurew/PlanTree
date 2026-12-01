import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_tree_node.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/threshold_draggable.dart';
import 'tree_drag_widgets.dart';
import 'tree_graph_edge_painter.dart';
import 'tree_graph_node_card.dart';
import 'tree_graph_parts.dart';

/// Interactive pan-and-zoom visual tree canvas rendering the attribution forest
/// as connected Linear cards with click-to-collapse subtrees and mind-map drag
/// reparenting.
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
    this.onReparentByDrag,
  });

  final List<TaskTreeNode> forest;
  final Set<String> collapsedIds;
  final TreeGraphOrientation orientation;
  final TreeGraphLayoutService layoutService;
  final ValueChanged<String> onToggleCollapse;
  final VoidCallback onExpandAll, onCollapseAll;
  final TaskContextMenuCallbacks Function(TreeGraphNodeLayout layout)
      buildMenuCallbacks;
  final void Function(TaskItem childTask, TaskItem? newParent)? onReparentByDrag;

  @override
  State<TreeGraphCanvas> createState() => _TreeGraphCanvasState();
}

class _TreeGraphCanvasState extends State<TreeGraphCanvas> {
  final TransformationController _transformController =
      TransformationController();
  final TimelineDragCancelController _dragCancel =
      TimelineDragCancelController();

  String? _hoveredDraggableNodeId;
  TaskItem? _draggingTask;
  TreeGraphNodeLayout? _hoveredTargetLayout;

  @override
  void dispose() {
    _dragCancel.dispose();
    _transformController.dispose();
    super.dispose();
  }

  void _zoomBy(double factor) {
    final double currentScale = _transformController.value.getMaxScaleOnAxis();
    final double targetScale = (currentScale * factor).clamp(0.45, 1.8);
    final double ratio = targetScale / currentScale;
    _transformController.value = _transformController.value.clone()
      ..scaleByDouble(ratio, ratio, ratio, 1.0);
  }

  void _resetZoom() => _transformController.value = Matrix4.identity();

  void _handleDragStarted(TaskItem task) {
    _dragCancel.beginDrag(
      onCancelled: () {
        if (mounted) {
          setState(() { _draggingTask = null; _hoveredTargetLayout = null; });
        }
      },
    );
    setState(() { _draggingTask = task; _hoveredTargetLayout = null; });
  }

  void _handleDragEnded() {
    _dragCancel.endDrag();
    if (mounted) {
      setState(() {
        _draggingTask = null;
        _hoveredTargetLayout = null;
        _hoveredDraggableNodeId = null;
      });
    }
  }

  TreeGraphEdgeLayout? _buildPreviewEdge(TreeGraphLayoutResult layout) {
    final TaskItem? dragged = _draggingTask;
    final TreeGraphNodeLayout? target = _hoveredTargetLayout;
    if (dragged == null || target == null) return null;
    TreeGraphNodeLayout? source;
    for (final TreeGraphNodeLayout item in layout.nodes) {
      if (item.node.task.id == dragged.id) {
        source = item;
        break;
      }
    }
    if (source == null) return null;
    final bool isHorizontal =
        layout.orientation == TreeGraphOrientation.horizontal;
    return TreeGraphEdgeLayout(
      fromTaskId: target.node.task.id,
      toTaskId: source.node.task.id,
      fromX: isHorizontal ? target.x + target.width : target.x + target.width / 2,
      fromY: isHorizontal ? target.y + target.height / 2 : target.y + target.height,
      toX: isHorizontal ? source.x : source.x + source.width / 2,
      toY: isHorizontal ? source.y + source.height / 2 : source.y,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TreeGraphLayoutResult layout = widget.layoutService.layoutForest(
      forest: widget.forest,
      collapsedNodeIds: widget.collapsedIds,
      orientation: widget.orientation,
    );
    final TreeGraphEdgeLayout? previewEdge = _buildPreviewEdge(layout);
    final bool allowCanvasPan =
        _hoveredDraggableNodeId == null && _draggingTask == null;

    return ColoredBox(
      key: const ValueKey<String>('tree_graph_canvas'),
      color: tokens.bgCanvas,
      child: LayoutBuilder(
        builder: (BuildContext _, BoxConstraints constraints) {
          final double width = math.max(layout.canvasWidth, constraints.maxWidth);
          final double height = math.max(layout.canvasHeight, constraints.maxHeight);

          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _transformController,
                  panEnabled: allowCanvasPan,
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
                              previewEdge: previewEdge,
                            ),
                          ),
                        ),
                        for (final TreeGraphNodeLayout item in layout.nodes)
                          Positioned(
                            key: ValueKey<String>('graph_pos_${item.node.task.id}'),
                            left: item.x, top: item.y, width: item.width, height: item.height,
                            child: TreeGraphNodeCard(
                              layout: item,
                              activeDraggingTask: _draggingTask,
                              dragCancelController: _dragCancel,
                              onToggleCollapse: () => widget.onToggleCollapse(item.node.task.id),
                              menuCallbacks: widget.buildMenuCallbacks(item),
                              onDraggableHoverChanged: (bool hovered) {
                                final String id = item.node.task.id;
                                if (hovered && _hoveredDraggableNodeId != id) {
                                  setState(() => _hoveredDraggableNodeId = id);
                                } else if (!hovered && _hoveredDraggableNodeId == id) {
                                  setState(() => _hoveredDraggableNodeId = null);
                                }
                              },
                              onDragStarted: _handleDragStarted,
                              onDragEnded: _handleDragEnded,
                              onDropHoverChanged: (TreeGraphNodeLayout? target) {
                                if (_hoveredTargetLayout?.node.task.id != target?.node.task.id) {
                                  setState(() => _hoveredTargetLayout = target);
                                }
                              },
                              onAcceptDrop: widget.onReparentByDrag == null
                                  ? null
                                  : (TaskItem c, TaskItem p) => widget.onReparentByDrag!(c, p),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_draggingTask != null && _draggingTask!.parentId != null && widget.onReparentByDrag != null)
                Positioned(
                  top: tokens.space3, left: 0, right: 0,
                  child: Center(
                    child: TreeDetachRootDropZone(
                      onDetachToRoot: (TaskItem t) => widget.onReparentByDrag!(t, null),
                    ),
                  ),
                ),
              Positioned(
                right: tokens.space4, bottom: tokens.space4,
                child: TreeCanvasControlsBar(
                  onExpandAll: widget.onExpandAll,
                  onCollapseAll: widget.onCollapseAll,
                  onZoomOut: () => _zoomBy(1 / 1.15),
                  onResetZoom: _resetZoom,
                  onZoomIn: () => _zoomBy(1.15),
                ),
              ),
              Positioned(
                left: tokens.space4, bottom: tokens.space4,
                child: IgnorePointer(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 4),
                    decoration: BoxDecoration(
                      color: tokens.bgSurface,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                      border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
                    ),
                    child: Text(
                      '拖节点至上层节点改挂 · 单击父节点折叠 · 右键菜单 · 拖空白平移',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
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
