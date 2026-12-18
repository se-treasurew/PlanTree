import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import 'preview_controller.dart';
import 'preview_node.dart';
import 'preview_scene_painter.dart';
import 'preview_viewport.dart';
import 'viewport_children.dart';
import 'workspace_drop_surface.dart';
import 'workspace_markers.dart';
import 'workspace_move_surface.dart';
import 'workspace_node_drag.dart';
import 'workspace_overview.dart';

class PreviewScene extends StatelessWidget {
  const PreviewScene({
    super.key,
    required this.controller,
    required this.index,
    required this.camera,
    required this.scale,
    required this.compact,
    required this.onOpen,
  });
  final PreviewController controller;
  final CanvasSceneIndex index;
  final TransformationController camera;
  final double scale;
  final bool compact;
  final ValueChanged<TreeDisplayNode> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    // The viewer rebuilds for every camera tick. Reuse only children of this
    // particular controller build, and evict widgets leaving the padded view.
    final cache = _ScenePool();
    final viewer = InteractiveViewer.builder(
      panEnabled:
          mobile || c is! WorkspaceTreeController || !c.editor.desktopSelecting,
      transformationController: camera,
      minScale: PreviewViewport.minZoom,
      maxScale: PreviewViewport.maxZoom,
      boundaryMargin: const EdgeInsets.all(double.infinity),
      builder: (context, viewport) => Builder(
        builder: (context) => _visible(
          context,
          cache,
          Rect.fromLTRB(
            viewport.point0.x,
            viewport.point0.y,
            viewport.point2.x,
            viewport.point2.y,
          ),
        ),
      ),
    );
    if (c is! WorkspaceTreeController || c.tasksOnly) return viewer;
    return c.layout.active
        ? WorkspaceMoveSurface(
            controller: c,
            camera: camera,
            index: index,
            scale: scale,
            child: viewer,
          )
        : WorkspaceDropSurface(
            controller: c,
            camera: camera,
            index: index,
            child: viewer,
          );
  }

  Widget _visible(BuildContext context, _ScenePool cache, Rect window) {
    final c = controller;
    if (c is! WorkspaceTreeController) {
      return _scene(context, cache, null, window);
    }
    return IgnorePointer(
      ignoring: c.editor.panning,
      child: !c.layout.active
          ? _scene(context, cache, null, window)
          : ValueListenableBuilder<CanvasMove?>(
              valueListenable: c.layout.motion,
              builder: (context, move, _) =>
                  _scene(context, cache, move, window),
            ),
    );
  }

  Widget _card(
    TreeDisplayNode node,
    CanvasDetail level,
    GestureTapUpCallback? pick,
    bool tallLane,
  ) {
    final c = controller;
    final child = PreviewNode(
      node: node,
      tallLane: tallLane,
      level: level,
      overviewPick: pick,
      controller: c,
      onOpen: () => onOpen(node),
    );
    if (c is! WorkspaceTreeController ||
        !c.layout.active ||
        c.editor.editing != null) {
      return child;
    }
    return WorkspaceNodeDrag(controller: c, node: node, child: child);
  }

  Widget _scene(
    BuildContext context,
    _ScenePool cache,
    CanvasMove? move,
    Rect window,
  ) {
    final t = context.tokens;
    final c = controller;
    final live = c is WorkspaceTreeController ? c : null;
    final zoom = camera.value.getMaxScaleOnAxis();
    final tallLane =
        live != null &&
        live.timeLanes &&
        !live.layout.active &&
        index.layout.nodes.isNotEmpty &&
        index.layout.nodes.first.height > index.layout.nodes.first.width / 2;
    final level = live == null
        ? CanvasDetail.standard
        : tallLane && zoom < .72
        ? CanvasDetail.overview
        : CanvasDetail.at(zoom);
    final dense = live != null && index.useMarkers(window.sceneBounds, zoom);
    final shown = index.visible(
      window.inflate(60).sceneBounds,
      move: move,
      scale: scale,
    );
    final selected = live != null && live.layout.active
        ? live.layout.selection
        : const <String>{};
    final lineWidth = level == CanvasDetail.overview
        ? (t.borderWidth / zoom).clamp(1.25, 6.0)
        : compact
        ? t.borderWidth
        : 1.25;
    final cards = <Widget>[];
    final foreground = <Widget>[];
    GestureTapUpCallback? pick;
    if (live != null && level == CanvasDetail.overview) {
      pick = (event) => pickOverviewNode(
        context,
        live,
        index,
        event.globalPosition,
        camera.value.getMaxScaleOnAxis(),
        onOpen,
      );
      cards.add(
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: pick,
          ),
        ),
      );
      if (dense) {
        final markers = CustomPaint(
          key: const ValueKey('canvas-markers'),
          painter: SceneMarkers(
            index,
            shown.nodes,
            live,
            t,
            zoom,
            cache.colors,
          ),
        );
        cards.add(
          Positioned.fill(
            key: const ValueKey('marker-surface'),
            child: WorkspaceMarkers(
              index: index,
              controller: live,
              pick: pick,
              open: onOpen,
              child: markers,
            ),
          ),
        );
      }
    }
    cache.begin((level, move?.ids));
    for (final item in shown.nodes) {
      final node = item.node;
      final id = node.nodeId;
      if (dense && live.editor.editing?.nodeId != id) {
        continue;
      }
      final layer = selected.contains(id) ? foreground : cards;
      layer.add(
        Positioned(
          key: ValueKey(id),
          left: item.x,
          top: item.y,
          width: item.width,
          height: item.height,
          child: cache.keep(id, () => _card(node, level, pick, tallLane)),
        ),
      );
    }
    return SizedBox(
      width: index.layout.canvasWidth,
      height: index.layout.canvasHeight,
      child: CustomPaint(
        painter: SceneBranches(
          index,
          shown,
          compact,
          t,
          lineWidth,
          timePath: live != null && live.timeLanes && !live.layout.active
              ? {
                  if (live.selected case final node?
                      when !live.editor.multi) ...[
                    node.nodeId,
                    ...live.projection.ancestors(node.nodeId),
                  ],
                }
              : null,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: cards..addAll(foreground),
        ),
      ),
    );
  }
}

class _ScenePool extends ViewportChildren {
  final colors = <String, Color>{};
}
