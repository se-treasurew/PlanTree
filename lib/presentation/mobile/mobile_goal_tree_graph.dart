import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import 'mobile_goal_tree_graph_controls.dart';
import 'mobile_goal_tree_graph_scene.dart';
import 'mobile_goal_tree_locator.dart';
import 'mobile_goal_tree_viewport.dart';

class MobileGoalTreeGraph extends StatefulWidget {
  const MobileGoalTreeGraph({
    super.key,
    required this.forest,
    required this.collapsedIds,
    required this.today,
    required this.viewport,
    required this.orientation,
    required this.landscape,
    required this.focusedTaskId,
    required this.focusRequest,
    required this.retainZoomForFocus,
    required this.onToggleCollapse,
    required this.onFocusTask,
    required this.onExpandAll,
    required this.onChooseParent,
    required this.onReparent,
  });

  final List<TaskTreeNode> forest;
  final Set<String> collapsedIds;
  final DateTime today;
  final MobileGoalTreeViewport viewport;
  final TreeGraphOrientation orientation;
  final bool landscape;
  final String? focusedTaskId;
  final int focusRequest;
  final bool retainZoomForFocus;
  final ValueChanged<String> onToggleCollapse;
  final ValueChanged<String> onFocusTask;
  final VoidCallback onExpandAll;
  final ValueChanged<TaskItem> onChooseParent;
  final void Function(TaskItem source, TaskItem? target) onReparent;

  @override
  State<MobileGoalTreeGraph> createState() => _MobileGoalTreeGraphState();
}

class _MobileGoalTreeGraphState extends State<MobileGoalTreeGraph> {
  final GlobalKey _detachToolbarKey = GlobalKey();
  final ValueNotifier<TreeDetachState> _detachToolbarState =
      ValueNotifier<TreeDetachState>(TreeDetachState.idle);
  List<TaskTreeNode>? _laidOutForest;
  Set<String>? _laidOutCollapse;
  double? _nodeHeight;
  TreeGraphLayoutResult? _layout;
  Map<String, Rect> _boundsById = const <String, Rect>{};
  late int _appliedFocusRequest = widget.focusRequest;

  @override
  void dispose() {
    _detachToolbarState.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    final String? taskId = await showMobileTreeLocator(context, widget.forest);
    if (mounted && taskId != null) widget.onFocusTask(taskId);
  }

  TreeGraphLayoutResult _updateLayout(Size size, double nodeHeight) {
    final MobileGoalTreeViewport viewport = widget.viewport;
    final bool couldZoomIn = viewport.canZoomIn;
    final bool couldZoomOut = viewport.canZoomOut;
    final TreeGraphLayoutResult? previous = _layout;
    final Rect? oldFocus = _boundsById[widget.focusedTaskId];
    final bool directionChanged =
        previous != null && previous.orientation != widget.orientation;
    final Rect? anchor =
        oldFocus != null && viewport.visibleScene.overlaps(oldFocus)
        ? oldFocus
        : null;
    if (previous == null ||
        directionChanged ||
        !identical(_laidOutForest, widget.forest) ||
        !identical(_laidOutCollapse, widget.collapsedIds) ||
        _nodeHeight != nodeHeight) {
      _layout =
          TreeGraphLayoutService(
            nodeWidth: 228,
            nodeHeight: nodeHeight,
            horizontalLevelGap: 44,
            horizontalSiblingGap: 16,
            verticalLevelGap: 44,
            verticalSiblingGap: 16,
            verticalTreeGap: 32,
            canvasPadding: 8,
          ).layoutForest(
            forest: widget.forest,
            collapsedNodeIds: widget.collapsedIds,
            orientation: widget.orientation,
          );
      _boundsById = <String, Rect>{
        for (final TreeGraphNodeLayout node in _layout!.nodes)
          node.node.task.id: treeNodeBounds(node),
      };
      _laidOutForest = widget.forest;
      _laidOutCollapse = widget.collapsedIds;
      _nodeHeight = nodeHeight;
    }
    final TreeGraphLayoutResult layout = _layout!;
    final Rect? focus = _boundsById[widget.focusedTaskId];
    viewport.updateGeometry(
      size,
      Size(layout.canvasWidth, layout.canvasHeight),
      oldAnchor: anchor?.center,
      newAnchor: anchor != null ? focus?.center : null,
    );
    if ((directionChanged && anchor == null) ||
        (oldFocus != null && focus == null)) {
      viewport.fit(notify: false);
    }
    if (_appliedFocusRequest != widget.focusRequest) {
      _appliedFocusRequest = widget.focusRequest;
      if (focus != null) {
        viewport.focus(
          focus,
          preserveScale: widget.retainZoomForFocus,
          notify: false,
        );
      }
    }
    if (couldZoomIn != viewport.canZoomIn ||
        couldZoomOut != viewport.canZoomOut) {
      // Geometry is prepared during layout. Refresh the sibling controls safely.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    return layout;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final double nodeHeight =
        90 + MediaQuery.textScalerOf(context).scale(12) * 3;
    final MobileGoalTreeViewport viewport = widget.viewport;
    return ColoredBox(
      key: const ValueKey<String>('mobile_tree_graph'),
      color: tokens.bgCanvas,
      child: Flex(
        direction: widget.landscape ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final TreeGraphLayoutResult layout = _updateLayout(
                  constraints.biggest,
                  nodeHeight,
                );
                return MobileGoalTreeScene(
                  layout: layout,
                  viewport: viewport,
                  today: widget.today,
                  focusedTaskId: widget.focusedTaskId,
                  detachToolbarKey: _detachToolbarKey,
                  detachToolbarState: _detachToolbarState,
                  onFocusTask: widget.onFocusTask,
                  onToggleCollapse: widget.onToggleCollapse,
                  onChooseParent: widget.onChooseParent,
                  onReparent: widget.onReparent,
                );
              },
            ),
          ),
          ListenableBuilder(
            listenable: viewport,
            builder: (BuildContext context, Widget? child) =>
                MobileGoalTreeGraphControls(
                  key: const ValueKey<String>('mobile_tree_graph_controls'),
                  vertical: widget.landscape,
                  detachToolbarKey: _detachToolbarKey,
                  detachToolbarState: _detachToolbarState,
                  onFit: viewport.fit,
                  onZoomIn: viewport.canZoomIn
                      ? () => viewport.zoomBy(1.2)
                      : null,
                  onZoomOut: viewport.canZoomOut
                      ? () => viewport.zoomBy(1 / 1.2)
                      : null,
                  onLocate: () => unawaited(_locate()),
                  onExpandAll: widget.collapsedIds.isEmpty
                      ? null
                      : widget.onExpandAll,
                ),
          ),
        ],
      ),
    );
  }
}
