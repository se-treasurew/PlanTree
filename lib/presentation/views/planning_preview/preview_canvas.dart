import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/canvas_board.dart';
import '../../../domain/models/canvas_layer.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import 'preview_controller.dart';
import 'preview_controls.dart';
import 'preview_scene.dart';
import 'preview_viewport.dart';
import 'time_lane_guide.dart';
import 'workspace_canvas_input.dart';
import 'workspace_floating_tools.dart';
import 'workspace_grid.dart';
import 'workspace_map.dart';

part 'preview_canvas_layout.dart';

class PreviewCanvas extends StatefulWidget {
  const PreviewCanvas({
    super.key,
    required this.controller,
    required this.onOpen,
    this.wide = false,
  });
  final bool wide;
  final PreviewController controller;
  final ValueChanged<TreeDisplayNode> onOpen;

  @override
  State<PreviewCanvas> createState() => _PreviewCanvasState();
}

class _PreviewCanvasState extends State<PreviewCanvas> {
  late final _camera = TransformationController()..addListener(_remember);
  CanvasSceneIndex? _index;
  late ForestLayout<TreeDisplayNode> _layout;
  TreeProjection? _tree;
  TreePerspective? _view;
  TreeGraphOrientation? _axis;
  CanvasBoard? _board;
  CanvasFrame? _frameLayout;
  double _scale = 0;
  int _request = -1;
  Size _size = Size.zero;
  Set<String> _folded = {};
  PreviewController get controller => widget.controller;
  bool _compact = false;
  bool _dockMap = false;
  PreviewViewport get viewport => PreviewViewport(_size, _layout);
  PreviewViewport get framing =>
      !_dockMap && controller is WorkspaceTreeController
      ? viewport.clearOfMap
      : viewport;

  void _remember() {
    if (_view case final key?) controller.cameras[key] = _camera.value.clone();
  }

  @override
  void dispose() {
    _camera.removeListener(_remember);
    _camera.dispose();
    super.dispose();
  }

  void _zoom(double factor) {
    final scale = (_camera.value.getMaxScaleOnAxis() * factor).clamp(
      PreviewViewport.minZoom,
      PreviewViewport.maxZoom,
    );
    _camera.value = viewport.move(_camera.toScene(viewport.center), scale);
  }

  void _frame({bool all = false, bool useSaved = false}) {
    _camera.value = framing.frame(
      selection: all ? null : controller,
      saved: useSaved ? controller.cameras[_view] : null,
      compact: _compact,
      auto: useSaved,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final active = controller;
    if (active is WorkspaceTreeController && active.layout.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, bounds) {
        final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.7);
        final editor = active is WorkspaceTreeController ? active.editor : null;
        final free = active is WorkspaceTreeController && active.layout.active;
        final lanes =
            active is WorkspaceTreeController && active.timeLanes && !free;
        final android = Theme.of(context).platform == TargetPlatform.android;
        // The first column can run through the lower left corner. Put the
        // closed map next to zoom, reserving a second row on narrow phones.
        _dockMap = lanes && android && !widget.wide;
        final stacked = _dockMap && bounds.maxWidth < 560;
        final secondRow = stacked ? t.touchTargetMin + t.space2 : 0.0;
        final footer = 58 + secondRow;
        final header = lanes ? t.space6 * scale + t.space2 : 0.0;
        _prepare(
          Size(
            bounds.maxWidth,
            (bounds.maxHeight - header - secondRow).clamp(0, double.infinity),
          ),
          scale,
        );
        final visible = active is WorkspaceTreeController
            ? active.layers.display(_layout)
            : _layout;
        if (_index?.layout != visible) _index = CanvasSceneIndex(visible);
        final grid = free && active.layers.showGrid
            ? WorkspaceGrid(_camera, _frameLayout!, _scale, t.borderStrong)
            : null;
        return Stack(
          children: [
            if (lanes)
              Positioned.fill(
                bottom: footer,
                child: TimeLaneGuide(
                  camera: _camera,
                  extent: _layout.canvasWidth,
                  height: header,
                  counts: active.laneCounts,
                  guides: active.layers.shows(CanvasLayer.guides),
                ),
              ),
            Positioned.fill(
              top: header,
              bottom: footer,
              child: WorkspaceCanvasInput(
                grid: grid,
                controller: controller,
                camera: _camera,
                index: _index!,
                frame: (all) => _frame(all: all),
                child: PreviewScene(
                  controller: controller,
                  index: _index!,
                  camera: _camera,
                  scale: _scale,
                  compact: _compact,
                  onOpen: widget.onOpen,
                ),
              ),
            ),
            if (active is WorkspaceTreeController && editor?.editing == null)
              Positioned.fill(
                top: header,
                bottom: _dockMap ? secondRow : footer,
                child: WorkspaceMap(
                  controller: active,
                  camera: _camera,
                  layout: visible,
                  compact: !widget.wide,
                  footerHeight: _dockMap ? 58 : 0,
                ),
              ),
            if (free && editor?.editing == null)
              Positioned.fill(
                bottom: footer,
                child: WorkspaceFloatingTools(controller: active),
              ),
            Positioned(
              left: _dockMap && !stacked
                  ? 2 * t.touchTargetMin + t.space6
                  : t.space2,
              right: t.space2,
              bottom: t.space2,
              child: CanvasControls(
                controller: controller,
                zoom: _zoom,
                fit: () => _frame(all: true),
                focus: () => _frame(),
                portraitWidth: _size.width < 600 ? _size.width : null,
                touch: _size.width < 600 || android,
                stacked: stacked,
              ),
            ),
          ],
        );
      },
    );
  }
}
