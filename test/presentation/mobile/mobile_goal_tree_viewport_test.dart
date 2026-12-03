import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_viewport.dart';

void main() {
  const Size phone = Size(360, 640);
  late MobileGoalTreeViewport camera;

  setUp(() => camera = MobileGoalTreeViewport());
  tearDown(() => camera.dispose());

  test('fits a very wide forest and keeps the matrix uniformly scaled', () {
    const Size forest = Size(2800, 220);
    int changes = 0;
    camera.addListener(() => changes++);
    camera.updateGeometry(phone, forest);

    final double fit = (phone.width - 32) / forest.width;
    expect(camera.scale, closeTo(fit, 1e-9));
    expect(camera.matrix.getMaxScaleOnAxis(), closeTo(fit, 1e-9));
    expect(camera.viewportFromScene(Offset.zero).dx, closeTo(16, 1e-9));
    expect(camera.visibleScene.right, greaterThan(forest.width));
    expect(camera.visibleScene.bottom, greaterThan(forest.height));
    expect(camera.canZoomOut, isFalse);
    expect(changes, 0);

    camera.zoomBy(50);
    expect(camera.scale, 2.5);
    expect(camera.canZoomIn, isFalse);
    camera.zoomBy(0.001);
    expect(camera.scale, closeTo(fit, 1e-9));
    expect(camera.matrix.getMaxScaleOnAxis(), closeTo(fit, 1e-9));
    expect(camera.isOverview, isTrue);
    expect(changes, 2);
  });

  test('can focus on a far node and pan back from a clamped edge', () {
    camera.updateGeometry(phone, const Size(1500, 200));
    const Rect farNode = Rect.fromLTWH(1230, 24, 220, 148);
    camera.focus(farNode);

    expect(camera.scale, 1);
    expect(camera.visibleScene.contains(farNode.topLeft), isTrue);
    expect(camera.visibleScene.contains(farNode.bottomRight), isTrue);
    final double centeredY = camera.translation.dy;

    camera.startGesture(const Offset(200, 320), 1);
    camera.updateGesture(const Offset(40, 400), 1, 1);
    final double zoomedMargin = phone.shortestSide * 0.35;
    expect(camera.translation.dx, phone.width - zoomedMargin - 1500);
    expect(camera.translation.dy, centeredY);
    camera.updateGesture(const Offset(51, 412), 1, 1);
    expect(camera.translation.dx, phone.width - zoomedMargin - 1500 + 11);
    expect(camera.translation.dy, centeredY);
  });

  test('keeps the selected anchor on geometry updates without notifying', () {
    const Size forest = Size(1800, 1600);
    camera.updateGeometry(phone, forest);
    camera.focus(
      Rect.fromCenter(center: const Offset(800, 700), width: 228, height: 148),
    );
    const Offset oldNode = Offset(900, 800);
    final Offset oldScreen = camera.viewportFromScene(oldNode);
    int changes = 0;
    camera.addListener(() => changes++);

    const Offset newNode = Offset(1030, 950);
    const Size landscape = Size(640, 360);
    camera.updateGeometry(
      landscape,
      forest,
      oldAnchor: oldNode,
      newAnchor: newNode,
    );
    final Offset newScreen = camera.viewportFromScene(newNode);
    expect(
      newScreen.dx,
      closeTo(oldScreen.dx * landscape.width / phone.width, 1e-9),
    );
    expect(
      newScreen.dy,
      closeTo(oldScreen.dy * landscape.height / phone.height, 1e-9),
    );
    expect(camera.scale, 1);
    expect(changes, 0);
  });

  test(
    'keeps the scene point anchored through pinch and pointer transitions',
    () {
      camera.updateGeometry(phone, const Size(2400, 2400));
      camera.focus(const Rect.fromLTWH(1100, 1100, 228, 148));
      const Offset start = Offset(180, 320);
      const Offset oneFingerEnd = Offset(210, 360);
      final Offset sceneStart = camera.sceneFromViewport(start);
      camera.startGesture(start, 1);
      camera.updateGesture(oneFingerEnd, 1, 1);
      expect(camera.viewportFromScene(sceneStart), oneFingerEnd);

      const Offset twoFingerCenter = Offset(175, 300);
      final Offset beforePinch = camera.translation;
      camera.updateGesture(twoFingerCenter, 1.2, 2);
      expect(camera.translation, beforePinch);
      final Offset underPinchCenter = camera.sceneFromViewport(twoFingerCenter);
      camera.updateGesture(twoFingerCenter, 1.8, 2);
      expect(camera.scale, closeTo(1.5, 1e-9));
      expect(
        (camera.viewportFromScene(underPinchCenter) - twoFingerCenter).distance,
        lessThan(1e-9),
      );

      final Offset beforeRelease = camera.translation;
      camera.updateGesture(const Offset(215, 360), 1, 1);
      expect(camera.translation, beforeRelease);
      camera.updateGesture(const Offset(232, 360), 1, 1);
      expect(camera.translation.dx, closeTo(beforeRelease.dx + 17, 1e-9));
      camera.endGesture();
    },
  );

  test('whole-tree overview follows the new geometry and silent focus is available', () {
    camera.updateGeometry(phone, const Size(600, 250));
    expect(camera.isOverview, isTrue);
    final double oldScale = camera.scale;
    camera.updateGeometry(const Size(620, 360), const Size(600, 250));
    expect(camera.isOverview, isTrue);
    expect(camera.scale, greaterThan(oldScale));
    int changes = 0;
    camera.addListener(() => changes++);
    camera.focus(const Rect.fromLTWH(350, 40, 220, 148), notify: false);
    expect(camera.isOverview, isFalse);
    expect(changes, 0);
    camera.fit(notify: false);
    expect(camera.isOverview, isTrue);
    expect(changes, 0);
  });

  test('computes animated fit/focus/double-tap poses and applies setPose', () {
    camera.updateGeometry(phone, const Size(1600, 900));
    expect(camera.isOverview, isTrue);

    final ViewportPose? zoomIn = camera.computeDoubleTapTarget(
      const Offset(200, 300),
    );
    expect(zoomIn, isNotNull);
    expect(zoomIn!.scale, greaterThanOrEqualTo(1.0));

    int changes = 0;
    camera.addListener(() => changes++);
    camera.setPose(zoomIn.scale, zoomIn.translation);
    expect(camera.scale, closeTo(zoomIn.scale, 1e-9));
    expect(camera.isOverview, isFalse);
    expect(changes, 1);

    final ViewportPose? resetTarget = camera.computeDoubleTapTarget(
      const Offset(200, 300),
    );
    final ViewportPose? fitTarget = camera.computeFitTarget();
    expect(resetTarget, fitTarget);
    camera.setPose(resetTarget!.scale, resetTarget.translation);
    expect(camera.isOverview, isTrue);
  });
}
