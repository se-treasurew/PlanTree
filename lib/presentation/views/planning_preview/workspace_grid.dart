import 'package:material_ui/material_ui.dart';

import '../../../domain/services/canvas_layout_service.dart';

/// Draw in viewport space to include the area outside the original forest.
/// At low zoom retain every second, fourth, ... point to avoid visual noise.
class WorkspaceGrid extends CustomPainter {
  WorkspaceGrid(this.camera, this.frame, this.scale, this.color)
    : super(repaint: camera);

  final TransformationController camera;
  final CanvasFrame frame;
  final double scale;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = camera.value;
    final zero = MatrixUtils.transformPoint(
      matrix,
      Offset(frame.originX, frame.originY),
    );
    var step =
        CanvasLayoutService.gridStep * scale * matrix.getMaxScaleOnAxis();
    if (!step.isFinite || step <= 0) return;
    while (step < 10) {
      step *= 2;
    }
    final ink = Paint()..color = color;
    for (var x = zero.dx % step; x < size.width; x += step) {
      for (var y = zero.dy % step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), .9, ink);
      }
    }
  }

  @override
  bool shouldRepaint(WorkspaceGrid oldDelegate) =>
      camera != oldDelegate.camera ||
      frame != oldDelegate.frame ||
      scale != oldDelegate.scale ||
      color != oldDelegate.color;
}
