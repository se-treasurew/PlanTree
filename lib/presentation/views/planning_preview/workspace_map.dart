import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../widgets/linear_surface_button.dart';
import 'preview_controller.dart';
import 'workspace_layer_menu.dart';
import 'workspace_map_geometry.dart';
import 'workspace_map_painter.dart';

class WorkspaceMap extends StatefulWidget {
  const WorkspaceMap({
    super.key,
    required this.controller,
    required this.layout,
    required this.camera,
    required this.compact,
    this.footerHeight = 0,
  });

  final double footerHeight;
  final WorkspaceTreeController controller;
  final ForestLayout<TreeDisplayNode> layout;
  final TransformationController camera;
  final bool compact;

  @override
  State<WorkspaceMap> createState() => _WorkspaceMapState();
}

class _WorkspaceMapState extends State<WorkspaceMap> {
  Offset? _grab;
  TransformationController get camera => widget.camera;

  void _move(WorkspaceMapGeometry map, Size view, Offset point) {
    final target = map.toScene(point - (_grab ?? Offset.zero));
    camera.value = WorkspaceMapGeometry.centerOn(
      target,
      camera.value.getMaxScaleOnAxis(),
      view,
    );
  }

  Widget _drawing(Size panel, Size view, Size scene) {
    final t = context.tokens;
    final map = WorkspaceMapGeometry(scene, panel);
    return Semantics(
      label: '小地图，点击跳转或拖动视口',
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          key: const ValueKey('map-surface'),
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTapUp: (d) => _move(map, view, d.localPosition),
          onPanStart: (d) {
            final rect = map.visibleRect(camera.value, view);
            final position = d.localPosition;
            _grab = rect.contains(position)
                ? position - rect.center
                : Offset.zero;
            _move(map, view, position);
          },
          onPanUpdate: (d) => _move(map, view, d.localPosition),
          onPanEnd: (_) => setState(() => _grab = null),
          onPanCancel: () => _grab = null,
          child: SizedBox.fromSize(
            size: panel,
            child: CustomPaint(
              foregroundPainter: WorkspaceMapWindow(camera, view, map, t),
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: WorkspaceMapPainter(
                    widget.layout,
                    map,
                    t,
                    widget.controller.layout.selection,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(WorkspaceMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layout != widget.layout) _grab = null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = widget.controller;
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    final scene = Size(widget.layout.canvasWidth, widget.layout.canvasHeight);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c.layout.motion,
        c.layout.link,
        c.draggingTask,
      ]),
      builder: (context, child) => Offstage(
        offstage: c.layout.dragging || c.draggingTask.value != null,
        child: child,
      ),
      child: LayoutBuilder(
        builder: (context, bounds) {
          // The footer holds the two switches, never part of the camera view.
          final docked = widget.footerHeight > 0;
          final view = Size(
            bounds.maxWidth,
            bounds.maxHeight - widget.footerHeight,
          );
          final short = view.height < 156 && view.width >= 340;
          final width = math.min(
            widget.compact ? (scene.aspectRatio < 1.25 ? 128.0 : 164.0) : 196.0,
            view.width - 4 * t.space2,
          );
          final height = math.min(
            mobile ? 96.0 : 120.0,
            short || docked
                ? view.height - 4 * t.space2
                : view.height - 5 * t.space2 - (mobile ? t.touchTargetMin : 32),
          );
          final fits = width >= 120 && height >= 40;
          final body = fits ? _drawing(Size(width, height), view, scene) : null;
          return ValueListenableBuilder<Matrix4>(
            valueListenable: camera,
            child: body,
            builder: (context, matrix, drawing) {
              final choice = c.layers.mapOpen;
              final auto =
                  !mobile &&
                  WorkspaceMapGeometry.overflows(matrix, scene, view);
              final open = fits && (_grab != null || (choice ?? auto));
              final zoom = Text(
                '${(matrix.getMaxScaleOnAxis() * 100).round()}%',
                style: AppTheme.tabular(
                  Theme.of(context).textTheme.bodySmall!
                      .copyWith(color: t.textSecondary),
                ),
              );
              final controls = Row(
                mainAxisSize: MainAxisSize.min,
                spacing: t.space1,
                children: [
                  if (widget.compact)
                    WorkspaceLayerButton(controller: c, compact: true),
                  LinearSurfaceButton(
                    key: const ValueKey('map-toggle'),
                    icon: open ? Icons.expand_more : Icons.map_outlined,
                    tooltip: open ? '收起小地图' : '展开小地图',
                    compact: true,
                    touchTarget: mobile,
                    isActive: open,
                    onTap: fits ? () => c.layers.setMap(!open) : null,
                  ),
                  if (!mobile && choice != null)
                    LinearSurfaceButton(
                      key: const ValueKey('map-auto'),
                      icon: Icons.settings_backup_restore,
                      tooltip: '恢复小地图自动展开',
                      compact: true,
                      onTap: () => c.layers.setMap(null),
                    ),
                  if (!docked && (open || !widget.compact)) zoom,
                ],
              );
              Widget frame(Widget contents) => DecoratedBox(
                decoration: BoxDecoration(
                  color: t.bgSurface,
                  borderRadius: BorderRadius.circular(t.radiusLg),
                  border: Border.all(
                    color: t.borderStrong,
                    width: t.borderWidth,
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.all(t.space1),
                  child: contents,
                ),
              );
              // Keep the zoom buttons beside the map at their normal size
              // while the larger map opens above the controls.
              final panel = Padding(
                padding: EdgeInsets.all(t.space1),
                child: docked && drawing != null
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: t.space2,
                        children: [drawing, zoom],
                      )
                    : drawing,
              );
              final sideBySide = short && !docked;
              final group = Flex(
                direction: sideBySide ? Axis.horizontal : Axis.vertical,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: sideBySide
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (open) docked ? frame(panel) : panel,
                  docked ? frame(controls) : controls,
                ],
              );
              return Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: EdgeInsets.all(t.space2)
                      .copyWith(bottom: docked ? t.space1 : t.space2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: docked ? group : frame(group),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
