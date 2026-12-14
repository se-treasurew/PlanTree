import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart' show Ticker, TickerProvider;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/task_lifecycle_service.dart';
import '../../domain/services/task_relation_service.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import '../views/tree_review/tree_graph_edge_painter.dart';
import '../views/tree_review/tree_graph_parts.dart';
import '../widgets/period_formatters.dart';
import 'mobile_goal_tree_graph_node.dart';
import 'mobile_goal_tree_viewport.dart';
import 'mobile_tree_node_frame.dart';

part 'mobile_goal_tree_camera_motion.dart';
part 'mobile_goal_tree_drag.dart';
part 'mobile_goal_tree_drag_gestures.dart';
part 'mobile_goal_tree_drag_hits.dart';
part 'mobile_goal_tree_drag_overlay.dart';
part 'mobile_goal_tree_graph_labels.dart';
part 'mobile_goal_tree_graph_painter.dart';

Rect treeNodeBounds(TreeGraphNodeLayout node) =>
    Rect.fromLTWH(node.x, node.y, node.width, node.height);

enum TreeDetachState { idle, draggingRoot, available, hovered }

/// Draws in the complete scene and upgrades smoothly from overview boxes to
/// interactive node cards with animated camera transitions and fling inertia.
class MobileGoalTreeScene extends StatefulWidget {
  const MobileGoalTreeScene({
    super.key,
    required this.layout,
    required this.viewport,
    required this.today,
    required this.focusedTaskId,
    required this.onFocusTask,
    required this.onToggleCollapse,
    required this.onExpandNode,
    required this.onChooseParent,
    required this.onAddChild,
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
  final ValueChanged<String> onExpandNode;
  final ValueChanged<TaskItem> onChooseParent;
  final ValueChanged<TaskItem> onAddChild;
  final void Function(TaskItem source, TaskItem? target) onReparent;
  final GlobalKey detachToolbarKey;
  final ValueNotifier<TreeDetachState> detachToolbarState;

  @override
  State<MobileGoalTreeScene> createState() => MobileGoalTreeSceneState();
}

class MobileGoalTreeSceneState extends State<MobileGoalTreeScene>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _TreeDragController _drag = _TreeDragController(
    this,
    onHoverExpand: _handleHoverExpand,
  )..addListener(_publishDetachState);
  late final AnimationController _cameraAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..addListener(_tickCameraAnim);
  late final Ticker _flingTicker = createTicker(_tickFling);
  late Size _viewportSize;
  final Set<int> _pointers = <int>{};
  bool _multiplePointers = false;
  bool _expandingDuringDrag = false;
  ViewportPose? _animFrom;
  ViewportPose? _animTo;
  Offset _flingVelocity = Offset.zero;
  Duration? _lastFlingElapsed;
  DateTime? _lastBlankTapAt;
  Offset? _lastBlankTapPos;
  int _lastScalePointerCount = 0;

  MobileGoalTreeViewport get viewport => widget.viewport;

  // Pan and zoom repaint many times without changing any task or period.
  late Set<String> _overdueIds = _collectOverdue();
  Set<String> _collectOverdue() => {
    for (final node in widget.layout.nodes)
      if (const TaskLifecycleService().isOverdue(node.node.task, widget.today))
        node.node.task.id,
  };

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
    if (oldWidget.today != widget.today || oldWidget.layout != widget.layout) {
      _overdueIds = _collectOverdue();
    }
    if (oldWidget.viewport != viewport) {
      oldWidget.viewport.removeListener(_handleViewportChange);
      viewport.addListener(_handleViewportChange);
    }
    if (!identical(oldWidget.layout, widget.layout) &&
        _expandingDuringDrag &&
        _drag.session != null &&
        _viewportSize == viewport.viewportSize) {
      _expandingDuringDrag = false;
      _drag.updateLayout(widget.layout);
      return;
    }
    _expandingDuringDrag = false;
    if (!identical(oldWidget.layout, widget.layout) ||
        oldWidget.viewport != viewport ||
        _viewportSize != viewport.viewportSize) {
      _stopCameraMotion();
      if (_drag.cancel(notify: false)) {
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
    _stopCameraMotion();
    viewport.endGesture();
    _drag.cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    viewport.removeListener(_handleViewportChange);
    _cameraAnim.dispose();
    _flingTicker.dispose();
    _drag.dispose();
    super.dispose();
  }

  void animateToPose(ViewportPose? target) => _animateToPose(target);

  void _handleHoverExpand(String taskId) {
    if (!mounted || _drag.session == null) return;
    _expandingDuringDrag = true;
    unawaited(HapticFeedback.selectionClick());
    widget.onExpandNode(taskId);
  }

  void _handleViewportChange() {
    if (_drag.session case final _TreeDragSession drag
        when viewport.scale != drag.scale) {
      _drag.cancel();
    }
  }

  void _publishDetachState() =>
      widget.detachToolbarState.value = _drag.detachState;

  void _handlePointerDown(PointerDownEvent event) {
    _stopCameraMotion();
    _pointers.add(event.pointer);
    if (_pointers.length < 2) return;
    _multiplePointers = true;
    _drag.cancel();
  }

  void _releasePointer(PointerEvent event) {
    _pointers.remove(event.pointer);
    if (_pointers.isEmpty) _multiplePointers = false;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return ClipRect(
      key: const ValueKey<String>('mobile_tree_canvas'),
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[viewport, _drag]),
        builder: (BuildContext context, Widget? child) {
          final bool detailed = viewport.scale >= _kDetailedScaleThreshold;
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
                    overdueIds: _overdueIds,
                    visible: visible,
                    detailed: detailed,
                    drag: drag,
                  ),
                  if (detailed)
                    for (final TreeGraphNodeLayout node in widget.layout.nodes)
                      if (identical(drag?.source, node) ||
                          visible.overlaps(treeNodeBounds(node)))
                        _positionedCard(node, drag),
                  if (drag == null && viewport.scale < _kSemanticOverviewScale)
                    _ZoomHintBanner(tokens: tokens),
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
}
