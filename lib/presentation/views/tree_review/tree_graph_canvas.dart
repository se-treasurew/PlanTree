import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_tree_node.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../widgets/instant_context_menu.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/threshold_draggable.dart';
import 'tree_drag_widgets.dart';
import 'tree_graph_edge_painter.dart';
import 'tree_graph_node_card.dart';
import 'tree_graph_parts.dart';
import 'tree_graph_viewport_controller.dart';

Future<Granularity?> showTreeCreateMenu(BuildContext context, Offset position) =>
    showInstantContextMenu<Granularity>(
      context: context,
      globalPosition: position,
      entries: const [
        InstantMenuActionItem(value: Granularity.year, icon: Icons.grid_view_outlined, label: '新建年任务'),
        InstantMenuActionItem(value: Granularity.month, icon: Icons.calendar_month_outlined, label: '新建月任务'),
        InstantMenuActionItem(value: Granularity.week, icon: Icons.view_week_outlined, label: '新建周任务'),
        InstantMenuActionItem(value: Granularity.day, icon: Icons.today_outlined, label: '新建日任务'),
      ],
    );

/// Zoomable tree with blank-space creation, right-drag panning (even during
/// node drags), and drag-to-reparent with automatic edge scrolling.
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
    required this.onBlankSecondaryTapUp,
    required this.buildMenuCallbacks,
    this.onReparentByDrag,
  });

  final List<TaskTreeNode> forest;
  final Set<String> collapsedIds;
  final TreeGraphOrientation orientation;
  final TreeGraphLayoutService layoutService;
  final ValueChanged<String> onToggleCollapse;
  final VoidCallback onExpandAll, onCollapseAll;
  final GestureTapUpCallback onBlankSecondaryTapUp;
  final TaskContextMenuCallbacks Function(TreeGraphNodeLayout layout) buildMenuCallbacks;
  final void Function(TaskItem childTask, TaskItem? newParent)? onReparentByDrag;

  @override
  State<TreeGraphCanvas> createState() => _TreeGraphCanvasState();
}

class _TreeGraphCanvasState extends State<TreeGraphCanvas> {
  final TreeGraphViewportController _viewport = TreeGraphViewportController();
  final TimelineDragCancelController _dragCancel =
      TimelineDragCancelController(cancelOnSecondaryClick: false);

  TaskItem? _draggingTask;
  TreeGraphNodeLayout? _hoveredTargetLayout;

  @override
  void dispose() {
    _viewport.dispose();
    _dragCancel.dispose();
    super.dispose();
  }

  void _handleDragStarted(TaskItem task) {
    _dragCancel.beginDrag(onCancelled: _stopDragTracking);
    _viewport.beginNodeDrag(hasParent: task.parentId != null);
    setState(() {
      _draggingTask = task;
      _hoveredTargetLayout = null;
    });
  }

  void _stopDragTracking() {
    _viewport.endNodeDrag();
    _dragCancel.endDrag();
    if (mounted) {
      setState(() {
        _draggingTask = null;
        _hoveredTargetLayout = null;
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
    final bool horiz = layout.orientation == TreeGraphOrientation.horizontal;
    return TreeGraphEdgeLayout(
      fromTaskId: target.node.task.id,
      toTaskId: source.node.task.id,
      fromX: horiz ? target.x + target.width : target.x + target.width / 2,
      fromY: horiz ? target.y + target.height / 2 : target.y + target.height,
      toX: horiz ? source.x : source.x + source.width / 2,
      toY: horiz ? source.y + source.height / 2 : source.y,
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

    return ColoredBox(
      key: const ValueKey<String>('tree_graph_canvas'),
      color: tokens.bgCanvas,
      child: LayoutBuilder(
        builder: (BuildContext _, BoxConstraints constraints) {
          final Size vp = constraints.biggest;
          final double w = math.max(layout.canvasWidth, vp.width);
          final double h = math.max(layout.canvasHeight, vp.height);
          _viewport.updateBounds(vp, w, h);

          return Listener(
            onPointerDown: _viewport.handlePointerDown,
            onPointerMove: _viewport.handlePointerMove,
            onPointerUp: (_) => _viewport.handlePointerUpOrCancel(),
            onPointerCancel: (_) => _viewport.handlePointerUpOrCancel(),
            onPointerSignal: _viewport.handlePointerSignal,
            child: ClipRect(
              child: ListenableBuilder(
                listenable: _viewport,
                builder: (BuildContext _, Widget? _) {
                  return Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: GestureDetector(
                          key: const ValueKey<String>('tree_graph_pan_surface'),
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (DragUpdateDetails d) => _viewport.panBy(d.delta),
                          onSecondaryTapUp: (TapUpDetails details) {
                            if (_draggingTask != null || _viewport.shouldSuppressContextMenu()) return;
                            widget.onBlankSecondaryTapUp(details);
                          },
                          child: const SizedBox.expand(),
                        ),
                      ),
                      Positioned.fill(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: 0.0, minHeight: 0.0,
                          maxWidth: double.infinity, maxHeight: double.infinity,
                          child: Transform(
                            key: const ValueKey<String>('tree_graph_transform'),
                            transform: _viewport.matrix,
                            alignment: Alignment.topLeft,
                            child: SizedBox(
                              width: w, height: h,
                              child: Stack(
                                children: <Widget>[
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: CustomPaint(
                                        painter: TreeGraphEdgePainter(
                                          edges: layout.edges,
                                          orientation: layout.orientation,
                                          tokens: tokens,
                                          previewEdge: previewEdge,
                                        ),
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
                                        shouldSuppressContextMenu: _viewport.shouldSuppressContextMenu,
                                        onDragStarted: _handleDragStarted,
                                        onDragEnded: _stopDragTracking,
                                        onDropHoverChanged: (TreeGraphNodeLayout? t) {
                                          if (_hoveredTargetLayout?.node.task.id != t?.node.task.id) {
                                            setState(() => _hoveredTargetLayout = t);
                                          }
                                        },
                                        onAcceptDrop: widget.onReparentByDrag == null
                                            ? null : (TaskItem c, TaskItem p) => widget.onReparentByDrag!(c, p),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: TreeEdgePanGlowOverlay(activeDelta: _viewport.activeEdgePan),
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
                        left: tokens.space4, right: tokens.space4, bottom: tokens.space4,
                        child: TreeCanvasControlsBar(
                          onExpandAll: widget.onExpandAll,
                          onCollapseAll: widget.onCollapseAll,
                          onZoomOut: () => _viewport.zoomAround(1 / 1.15, vp.center(Offset.zero)),
                          onResetZoom: _viewport.reset,
                          onZoomIn: () => _viewport.zoomAround(1.15, vp.center(Offset.zero)),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
