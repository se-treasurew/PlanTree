import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// One contain transform for painting, hit testing and viewport dragging.
/// The drawing is in the same positive scene coordinates as InteractiveViewer,
/// including any translation applied for negative free-layout positions.
class WorkspaceMapGeometry {
  WorkspaceMapGeometry(this.scene, Size panel)
    : scale = math.min(panel.width / scene.width, panel.height / scene.height) {
    content = Rect.fromCenter(
      center: panel.center(Offset.zero),
      width: scene.width * scale,
      height: scene.height * scale,
    );
  }

  final Size scene;
  final double scale;
  late final Rect content;

  Offset toMap(Offset point) => content.topLeft + point * scale;

  Offset toScene(Offset point) {
    final value = (point - content.topLeft) / scale;
    return Offset(
      value.dx.clamp(0, scene.width),
      value.dy.clamp(0, scene.height),
    );
  }

  Rect visibleRect(Matrix4 camera, Size viewport) {
    final zoom = camera.getMaxScaleOnAxis();
    final start = Offset(-camera.entry(0, 3), -camera.entry(1, 3)) / zoom;
    return toMap(start) & (viewport * (scale / zoom));
  }

  static bool overflows(Matrix4 camera, Size scene, Size viewport) {
    final bounds = MatrixUtils.transformRect(camera, Offset.zero & scene);
    // Tolerate fractional-device-pixel jitter around a fitted view.
    return bounds.left < -1 ||
        bounds.top < -1 ||
        bounds.right > viewport.width + 1 ||
        bounds.bottom > viewport.height + 1;
  }

  static Matrix4 centerOn(Offset target, double zoom, Size viewport) {
    final shift = viewport.center(Offset.zero) - target * zoom;
    return Matrix4.identity()
      ..translateByDouble(shift.dx, shift.dy, 0, 1)
      ..scaleByDouble(zoom, zoom, zoom, 1);
  }
}
