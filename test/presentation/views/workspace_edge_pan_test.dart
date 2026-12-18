import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_edge_pan.dart';

void main() {
  const size = Size(320, 200);
  Offset speed(double x, double y) =>
      WorkspaceEdgePan.velocity(Offset(x, y), size);

  test('only the inner edge bands pan, with independent axes', () {
    expect(speed(160, 100), Offset.zero);
    expect(speed(31, 100).dx, greaterThan(0));
    expect(speed(1, 100).dx, greaterThan(speed(31, 100).dx));
    expect(speed(20, 180), const Offset(144, -144));
    expect(speed(300, 20), const Offset(-144, 144));
    expect(speed(-1, 40), Offset.zero);
    expect(speed(50, 200), Offset.zero);
    expect(speed(320, 0), Offset.zero);
    expect(WorkspaceEdgePan.velocity(Offset.zero, Size.zero), Offset.zero);
    expect(
      WorkspaceEdgePan.velocity(const Offset(9, 9), const Size(18, 18)),
      Offset.zero,
    );
  });

  test(
    'automatic layout stops at the drawing without pulling a panned view back',
    () {
      Offset limit(Offset delta, Rect drawing) =>
          WorkspaceEdgePan.limit(delta, drawing, size);
      const step = Offset(12, -16);
      expect(
        limit(step, const Rect.fromLTWH(-6, 0, 500, 208)),
        const Offset(6, -8),
      );
      expect(
        limit(-step, const Rect.fromLTWH(0, -5, 324, 600)),
        const Offset(-4, 5),
      );
      expect(limit(step, const Rect.fromLTWH(80, 10, 220, 80)), Offset.zero);
      expect(limit(step, const Rect.fromLTWH(4, -500, 900, 420)), Offset.zero);
      expect(limit(-step, const Rect.fromLTWH(4, -500, 900, 420)), -step);
    },
  );

  testWidgets(
    'a long frame is capped and leaving the viewport stops the ticker',
    (t) async {
      final camera = TransformationController(
        Matrix4.identity()..scaleByDouble(.25, .25, .25, 1),
      );
      final pan = WorkspaceEdgePan(t, (delta) {
        WorkspaceEdgePan.translate(camera, delta);
        return true;
      });
      addTearDown(camera.dispose);
      addTearDown(pan.dispose);
      pan.track(const Offset(312, 100), size);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(camera.value.entry(0, 3), closeTo(-11.52, .001));
      expect(camera.value.getMaxScaleOnAxis(), .25);
      pan.track(const Offset(340, 100), size);
      final last = camera.value.clone();
      await t.pumpAndSettle();
      expect(camera.value, last);
      pan.track(const Offset(8, 100), size);
      await t.pump();
      await t.pump(const Duration(milliseconds: 40));
      expect(camera.value.entry(0, 3), closeTo(0, .001));
      pan.track(const Offset(110, 120), size);
      await t.pumpAndSettle();
    },
  );
}
