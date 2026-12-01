import 'dart:math' as math;

import 'package:flutter/gestures.dart';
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
/// reparenting (zero GestureArena conflict with Windows mouse drags).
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
  static const double _minScale = 0.45, _maxScale = 1.8, _margin = 240.0;

  final TimelineDragCancelController _dragCancel =
      TimelineDragCancelController();

  Offset _panOffset = Offset.zero;
  double _scale = 1.0;
  TaskItem? _draggingTask;
  TreeGraphNodeLayout? _hoveredTargetLayout;

  @override
  void dispose() {
    _dragCancel.dispose();
    super.dispose();
  }

  Matrix4 get _transformMatrix => Matrix4.identity()
    ..translateByDouble(_panOffset.dx, _panOffset.dy, 0.0, 1.0)
    ..scaleByDouble(_scale, _scale, 1.0, 1.0);

  Offset _clampPan(Offset raw, Size vp, double contentW, double contentH) {
    final double minX = math.min(0.0, vp.width - contentW * _scale) - _margin;
    final double minY = math.min(0.0, vp.height - contentH * _scale) - _margin;
    return Offset(raw.dx.clamp(minX, _margin).toDouble(), raw.dy.clamp(minY, _margin).toDouble());
  }

  void _panBy(Offset delta, Size vp, double w, double h) {
    if (_draggingTask != null) return;
    setState(() => _panOffset = _clampPan(_panOffset + delta, vp, w, h));
  }

  void _zoomAround(double factor, Offset focal, Size vp, double w, double h) {
    final double nextScale = (_scale * factor).clamp(_minScale, _maxScale).toDouble();
    if ((nextScale - _scale).abs() < 0.0001) return;
    final Offset scenePoint = (focal - _panOffset) / _scale;
    setState(() {
      _scale = nextScale;
      _panOffset = _clampPan(focal - scenePoint * nextScale, vp, w, h);
    });
  }

  void _handlePointerSignal(PointerSignalEvent e, Size vp, double w, double h) {
    if (e is! PointerScrollEvent || e.scrollDelta.dy == 0) return;
    _zoomAround(math.exp(-e.scrollDelta.dy / 300.0), e.localPosition, vp, w, h);
  }

  void _resetZoom() => setState(() { _scale = 1.0; _panOffset = Offset.zero; });

  void _handleDragStarted(TaskItem task) {
    _dragCancel.beginDrag(
      onCancelled: () {
        if (mounted) setState(() { _draggingTask = null; _hoveredTargetLayout = null; });
      },
    );
    setState(() { _draggingTask = task; _hoveredTargetLayout = null; });
  }

  void _handleDragEnded() {
    _dragCancel.endDrag();
    if (mounted) setState(() { _draggingTask = null; _hoveredTargetLayout = null; });
  }

  TreeGraphEdgeLayout? _buildPreviewEdge(TreeGraphLayoutResult layout) {
    final TaskItem? dragged = _draggingTask;
    final TreeGraphNodeLayout? target = _hoveredTargetLayout;
    if (dragged == null || target == null) return null;
    TreeGraphNodeLayout? source;
    for (final TreeGraphNodeLayout item in layout.nodes) {
      if (item.node.task.id == dragged.id) { source = item; break; }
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

          return Listener(
            onPointerSignal: (PointerSignalEvent e) => _handlePointerSignal(e, vp, w, h),
            child: ClipRect(
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: GestureDetector(
                      key: const ValueKey<String>('tree_graph_pan_surface'),
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (DragUpdateDetails d) => _panBy(d.delta, vp, w, h),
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
                        transform: _transformMatrix,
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
                      onZoomOut: () => _zoomAround(1 / 1.15, vp.center(Offset.zero), vp, w, h),
                      onResetZoom: _resetZoom,
                      onZoomIn: () => _zoomAround(1.15, vp.center(Offset.zero), vp, w, h),
                    ),
                  ),
                  Positioned(left: tokens.space4, bottom: tokens.space4, child: const TreeCanvasHintPill()),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
