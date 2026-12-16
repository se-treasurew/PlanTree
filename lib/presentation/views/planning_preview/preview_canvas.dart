import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/compact_tree_layout.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../tree_review/tree_graph_edge_painter.dart';
import 'preview_controller.dart';
import 'preview_controls.dart';
import 'preview_node.dart';
import 'preview_viewport.dart';
import 'workspace_canvas_input.dart';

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
    final compact = size.width < 600 && controller.compactPhone;
    final changedAxis = controller.orientation != _axis || compact != _compact;
    // A taller toolbar or selection panel must not reset the user's zoom.
    final resized = _size.width != size.width || _scale != scale;
    final shorter = size.height < _size.height;
    _size = size;
    final switching =
        controller is WorkspaceTreeController &&
        _view != controller.perspective;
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
      _layout = compact
          ? layoutCompactTree(
              _tree!,
              folded: _folded,
              availableWidth: size.width,
              scale: scale,
            )
          : ForestLayoutService<TreeDisplayNode>(
              nodeWidth: 192 * scale,
              nodeHeight: 60 * scale,
              horizontalLevelGap: 28,
              horizontalSiblingGap: 8,
              verticalLevelGap: 40,
              verticalSiblingGap: 16,
              canvasPadding: 16,
            ).layoutForest(
              forest: _tree!.roots,
              collapsedNodeIds: _folded,
              orientation: _axis!,
            );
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
    return LayoutBuilder(
      builder: (context, bounds) {
        _prepare(
          bounds.biggest,
          MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.7),
        );
        final active = controller;
        final editor = active is WorkspaceTreeController ? active.editor : null;
        final mobile = Theme.of(context).platform == TargetPlatform.android;
        return Stack(
          children: [
            Positioned.fill(
              bottom: 58,
              child: WorkspaceCanvasInput(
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
                    return IgnorePointer(
                      ignoring: editor?.panning == true,
                      child: SizedBox(
                        width: _layout.canvasWidth,
                        height: _layout.canvasHeight,
                        child: CustomPaint(
                          painter: _compact
                              ? CompactEdges(
                                  _layout.edges,
                                  t.borderStrong,
                                  t.borderWidth,
                                )
                              : TreeGraphEdgePainter(
                                  edges: _layout.edges,
                                  orientation: _layout.orientation,
                                  tokens: t,
                                ),
                          child: Stack(
                            children: [
                              for (final item in _layout.nodes)
                                if (window.overlaps(
                                  Rect.fromLTWH(
                                    item.x,
                                    item.y,
                                    item.width,
                                    item.height,
                                  ),
                                ))
                                  Positioned(
                                    key: ValueKey(item.node.nodeId),
                                    left: item.x,
                                    top: item.y,
                                    width: item.width,
                                    height: item.height,
                                    child: PreviewNode(
                                      node: item.node,
                                      controller: controller,
                                      onOpen: () => widget.onOpen(item.node),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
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
                portrait: _size.width < 600,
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
