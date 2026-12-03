import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show Ticker, TickerProvider;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/task_relation_service.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import '../views/tree_review/tree_graph_edge_painter.dart';
import '../views/tree_review/tree_graph_parts.dart';
import '../widgets/period_formatters.dart';
import 'mobile_goal_tree_graph_node.dart';
import 'mobile_goal_tree_viewport.dart';

part 'mobile_goal_tree_drag.dart';
part 'mobile_goal_tree_drag_gestures.dart';
part 'mobile_goal_tree_drag_hits.dart';
part 'mobile_goal_tree_drag_overlay.dart';
part 'mobile_goal_tree_graph_painter.dart';

Rect treeNodeBounds(TreeGraphNodeLayout node) =>
    Rect.fromLTWH(node.x, node.y, node.width, node.height);

enum TreeDetachState { idle, available, hovered }

/// Draws in the complete scene but hit-tests detailed cards in viewport space.
class MobileGoalTreeScene extends StatefulWidget {
  const MobileGoalTreeScene({
    super.key,
    required this.layout,
    required this.viewport,
    required this.today,
    required this.focusedTaskId,
    required this.onFocusTask,
    required this.onToggleCollapse,
    required this.onChooseParent,
    required this.onReparent,
    required this.detachToolbarKey,
    required this.detachToolbarState,
  });

  final TreeGraphLayoutResult layout;
  final MobileGoalTreeViewport viewport;
  final DateTime today;
  final String? focusedTaskId;
  final ValueChanged<String> onFocusTask;
  final ValueChanged<String> onToggleCollapse;
  final ValueChanged<TaskItem> onChooseParent;
  final void Function(TaskItem source, TaskItem? target) onReparent;
  final GlobalKey detachToolbarKey;
  final ValueNotifier<TreeDetachState> detachToolbarState;

  @override
  State<MobileGoalTreeScene> createState() => _MobileGoalTreeSceneState();
}

class _MobileGoalTreeSceneState extends State<MobileGoalTreeScene>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _TreeDragController _drag = _TreeDragController(this)
    ..addListener(_publishDetachState);
  late Size _viewportSize;
  final Set<int> _pointers = <int>{};
  bool _multiplePointers = false;

  MobileGoalTreeViewport get viewport => widget.viewport;

  @override
  void initState() {
    super.initState();
    _viewportSize = viewport.viewportSize;
    viewport.addListener(_handleViewportChange);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant MobileGoalTreeScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewport != viewport) {
      oldWidget.viewport.removeListener(_handleViewportChange);
      viewport.addListener(_handleViewportChange);
    }
    if (!identical(oldWidget.layout, widget.layout) ||
        oldWidget.viewport != viewport ||
        _viewportSize != viewport.viewportSize) {
      if (_drag.cancel(notify: false)) {
        // The sibling toolbar cannot be marked dirty during this layout.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _publishDetachState();
        });
      }
    }
    _viewportSize = viewport.viewportSize;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _pointers.clear();
    _multiplePointers = false;
    viewport.endGesture();
    _drag.cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    viewport.removeListener(_handleViewportChange);
    _drag.dispose();
    super.dispose();
  }

  void _handleViewportChange() {
    final _TreeDragSession? drag = _drag.session;
    if (drag != null && viewport.scale != drag.scale) _drag.cancel();
  }

  void _publishDetachState() =>
      widget.detachToolbarState.value = _drag.detachState;

  void _handlePointerDown(PointerDownEvent event) {
    _pointers.add(event.pointer);
    if (_pointers.length < 2) return;
    _multiplePointers = true;
    _drag.cancel();
  }

  void _releasePointer(PointerEvent event) {
    _pointers.remove(event.pointer);
    if (_pointers.isEmpty) _multiplePointers = false;
  }

  Offset _local(Offset global) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(global);

  void _startDrag(TreeGraphNodeLayout source, Offset global) {
    if (_multiplePointers || _pointers.length != 1) return;
    _drag.begin(
      source: source,
      pointer: _local(global),
      viewport: viewport,
      layout: widget.layout,
      tokens: context.tokens,
    );
    unawaited(HapticFeedback.selectionClick());
  }

  void _moveDrag(Offset global) {
    if (_drag.session != null) {
      _drag.move(_local(global), overToolbar: _isOverDetachToolbar(global));
    }
  }

  void _finishDrag(Offset global) {
    if (_drag.session != null) {
      _drag.finish(
        _local(global),
        widget.onReparent,
        overToolbar: _isOverDetachToolbar(global),
      );
    }
  }

  void _selectAt(Offset position) {
    final Offset scenePoint = viewport.sceneFromViewport(position);
    for (final TreeGraphNodeLayout node in widget.layout.nodes) {
      if (treeNodeBounds(node).contains(scenePoint)) {
        widget.onFocusTask(node.node.task.id);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return ClipRect(
      key: const ValueKey<String>('mobile_tree_canvas'),
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[viewport, _drag]),
        builder: (BuildContext context, Widget? child) {
          final bool detailed = viewport.scale >= 1;
          final Rect visible = viewport.visibleScene.inflate(tokens.space6);
          final _TreeDragSession? drag = _drag.session;
          return Semantics(
            label: detailed ? '目标树形图' : '目标树全览，可通过定位浏览任务',
            child: _gestureSurface(
              detailed: detailed,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  _TreeSceneBackdrop(
                    scene: widget,
                    visible: visible,
                    previewEdge: drag?.previewEdge,
                  ),
                  if (detailed)
                    for (final TreeGraphNodeLayout node in widget.layout.nodes)
                      if (identical(drag?.source, node) ||
                          visible.overlaps(treeNodeBounds(node)))
                        _positionedCard(node),
                  if (drag != null)
                    Positioned.fill(child: _TreeDragOverlay(drag: drag)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _positionedCard(TreeGraphNodeLayout node) {
    final String id = node.node.task.id;
    final Offset origin = viewport.viewportFromScene(Offset(node.x, node.y));
    return Positioned(
      key: ValueKey<String>('mobile_graph_pos_$id'),
      left: origin.dx,
      top: origin.dy,
      width: node.width * viewport.scale,
      height: node.height * viewport.scale,
      child: FittedBox(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: node.width,
          height: node.height,
          child: MobileGoalTreeGraphNode(
            layout: node,
            today: widget.today,
            focused: id == widget.focusedTaskId,
            onToggleCollapse: () => widget.onToggleCollapse(id),
            onChooseParent: () => widget.onChooseParent(node.node.task),
            onDragStart: (Offset global) => _startDrag(node, global),
            onDragMove: _moveDrag,
            onDragEnd: _finishDrag,
          ),
        ),
      ),
    );
  }
}
