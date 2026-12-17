import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/canvas_board.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import 'preview_controller.dart';
import 'preview_controls.dart';
import 'preview_scene.dart';
import 'preview_viewport.dart';
import 'workspace_canvas_input.dart';
import 'workspace_floating_tools.dart';
import 'workspace_grid.dart';

class PreviewCanvas extends StatefulWidget {
  const PreviewCanvas({
    super.key,
    required this.controller,
    required this.onOpen,
  });
  final PreviewController controller;
  final ValueChanged<TreeDisplayNode> onOpen;

  @override
  State<PreviewCanvas> createState() => _PreviewCanvasState();
}

class _PreviewCanvasState extends State<PreviewCanvas> {
  final _camera = TransformationController();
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
  PreviewViewport get viewport => PreviewViewport(_size, _layout);

  @override
  void initState() {
    super.initState();
    _camera.addListener(_remember);
  }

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
    _camera.value = viewport.frame(
      selection: all ? null : controller,
      saved: useSaved ? controller.cameras[_view] : null,
      compact: _compact,
      auto: useSaved,
    );
  }

  void _prepare(Size size, double scale) {
    final active = controller;
    final free = active is WorkspaceTreeController && active.layout.active
        ? active.layout
        : null;
    final board = active is WorkspaceTreeController
        ? active.layout.board
        : null;
    final useRows = size.width < 600 && controller.compactPhone;
    final compact = free == null && useRows;
    final changedAxis = controller.orientation != _axis || compact != _compact;
    // A taller toolbar or selection panel must not reset the user's zoom.
    final resized = _size.width != size.width || _scale != scale;
    final shorter = size.height < _size.height;
    if (resized) free?.cancel();
    _size = size;
    final switching =
        controller is WorkspaceTreeController &&
        (_view != controller.perspective || _board?.key != board?.key);
    final passiveUpdate =
        controller is WorkspaceTreeController &&
        _view == controller.perspective &&
        _request == controller.focusRequest &&
        _tree != controller.projection &&
        controller.selected == null &&
        !changedAxis &&
        !resized;
    final changed =
        changedAxis ||
        _board != board ||
        _tree != controller.projection ||
        resized ||
        _folded.length != controller.folded.length ||
        !_folded.containsAll(controller.folded);
    if (changed) {
      _axis = controller.orientation;
      _scale = scale;
      _tree = controller.projection;
      _view = controller.perspective;
      _folded = Set.of(controller.folded);
      _compact = compact;
      if (resized && !switching && _request >= 0) {
        controller.cameras.clear();
      }
      final base = const CanvasLayoutService().automatic(
        _tree!,
        _folded,
        _axis!,
        scale: free == null ? scale : 1,
        compactWidth: useRows ? size.width : null,
      );
      final previous = _frameLayout;
      final current = _frameLayout = free?.frame(base, scale);
      _layout = current?.layout ?? base;
      final sameBoard = board != null && _board?.key == board.key;
      _board = board;
      if (sameBoard &&
          previous != null &&
          current != null &&
          !resized &&
          _request == controller.focusRequest) {
        // The left-most card can cross the world origin. Hold every other
        // card at its original screen position, including at fractional zoom.
        _camera.value = _camera.value.clone()
          ..translateByDouble(
            previous.originX - current.originX,
            previous.originY - current.originY,
            0,
            1,
          );
        if (viewport.hasVisibleNode(_camera.value)) return;
      }
    }
    if (passiveUpdate && viewport.hasVisibleNode(_camera.value)) return;
    if (changed ||
        _request != controller.focusRequest ||
        (shorter && !viewport.hasVisibleNode(_camera.value))) {
      _request = controller.focusRequest;
      final saved = switching && controller.selected == null
          ? controller.cameras[_view]
          : null;
      if (saved != null && viewport.hasVisibleNode(saved)) {
        _camera.value = saved.clone();
      } else {
        _frame(useSaved: true);
      }
    }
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
        _prepare(
          bounds.biggest,
          MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.7),
        );
        final editor = active is WorkspaceTreeController ? active.editor : null;
        final mobile = Theme.of(context).platform == TargetPlatform.android;
        final free = active is WorkspaceTreeController && active.layout.active;
        final grid = free && active.layout.snapToGrid
            ? WorkspaceGrid(_camera, _frameLayout!, _scale, t.borderStrong)
            : null;
        return Stack(
          children: [
            Positioned.fill(
              bottom: 58,
              child: WorkspaceCanvasInput(
                grid: grid,
                controller: controller,
                camera: _camera,
                layout: _layout,
                frame: (all) => _frame(all: all),
                child: InteractiveViewer.builder(
                  panEnabled: mobile || editor?.desktopSelecting != true,
                  transformationController: _camera,
                  minScale: PreviewViewport.minZoom,
                  maxScale: PreviewViewport.maxZoom,
                  boundaryMargin: const EdgeInsets.all(double.infinity),
                  builder: (context, viewport) {
                    final window = Rect.fromLTRB(
                      viewport.point0.x,
                      viewport.point0.y,
                      viewport.point2.x,
                      viewport.point2.y,
                    ).inflate(60);
                    return PreviewScene(
                      controller: controller,
                      layout: _layout,
                      camera: _camera,
                      window: window,
                      scale: _scale,
                      compact: _compact,
                      onOpen: widget.onOpen,
                    );
                  },
                ),
              ),
            ),
            if (free && editor?.editing == null)
              Positioned.fill(
                bottom: 58,
                child: WorkspaceFloatingTools(controller: active),
              ),
            Positioned(
              left: t.space2,
              right: t.space2,
              bottom: t.space2,
              child: CanvasControls(
                controller: controller,
                zoom: _zoom,
                fit: () => _frame(all: true),
                focus: () => _frame(),
                portraitWidth: _size.width < 600 ? _size.width : null,
                touch:
                    _size.width < 600 ||
                    Theme.of(context).platform == TargetPlatform.android,
              ),
            ),
          ],
        );
      },
    );
  }
}
