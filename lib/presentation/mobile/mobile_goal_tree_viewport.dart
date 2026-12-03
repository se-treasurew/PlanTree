import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

typedef ViewportPose = ({double scale, Offset translation});

/// A uniform camera for the bounded, phone-sized viewport of a larger tree.
class MobileGoalTreeViewport extends ChangeNotifier {
  static const double _fitMargin = 16;
  static const double _maxScale = 2.5;
  static const double _scaleTolerance = 1e-9;

  Size _viewport = Size.zero;
  Size _scene = Size.zero;
  double _fitScale = 1;
  double _scale = 1;
  Offset _translation = Offset.zero;

  int? _gesturePointerCount;
  Offset? _gestureAnchor;
  double _gestureStartScale = 1;
  double _gestureScaleBaseline = 1;

  double get scale => _scale;
  double get fitScale => _fitScale;
  Size get viewportSize => _viewport;
  Offset get translation => _translation;
  bool get isOverview => (_scale - _fitScale).abs() < _scaleTolerance;
  bool get canZoomIn => _hasGeometry && _maxScale - _scale > _scaleTolerance;
  bool get canZoomOut => _hasGeometry && !isOverview;

  bool get _hasGeometry => !_viewport.isEmpty && !_scene.isEmpty;
  Offset get _center => _viewport.center(Offset.zero);

  Matrix4 get matrix => Matrix4.identity()
    ..translateByDouble(_translation.dx, _translation.dy, 0, 1)
    ..scaleByDouble(_scale, _scale, _scale, 1);

  Offset sceneFromViewport(Offset point) => (point - _translation) / _scale;

  Offset viewportFromScene(Offset point) => _translation + point * _scale;

  Rect get visibleScene => Rect.fromPoints(
    sceneFromViewport(Offset.zero),
    sceneFromViewport(Offset(_viewport.width, _viewport.height)),
  );

  /// Updates layout synchronously for the current build. A still-visible task
  /// can supply its old and new scene positions to stay under the same anchor.
  void updateGeometry(
    Size viewport,
    Size scene, {
    Offset? oldAnchor,
    Offset? newAnchor,
  }) {
    if (viewport.isEmpty || scene.isEmpty) return;
    if (viewport == _viewport && scene == _scene && oldAnchor == newAnchor) {
      return;
    }
    final bool refit = !_hasGeometry || isOverview;
    final Offset knownScenePoint = oldAnchor ?? sceneFromViewport(_center);
    final Offset screenPoint = viewportFromScene(knownScenePoint);
    final Size oldViewport = _viewport;
    _viewport = viewport;
    _scene = scene;
    _fitScale = math.min(
      1,
      math.min(
        _insetLength(viewport.width) / scene.width,
        _insetLength(viewport.height) / scene.height,
      ),
    );
    endGesture();
    if (refit) {
      fit(notify: false);
      return;
    }

    final Offset newScreenPoint = Offset(
      screenPoint.dx * viewport.width / oldViewport.width,
      screenPoint.dy * viewport.height / oldViewport.height,
    );
    _placeAnchor(
      newAnchor ?? knownScenePoint,
      newScreenPoint,
      _scale,
      notify: false,
    );
  }

  ViewportPose? computeFitTarget() {
    if (!_hasGeometry) return null;
    return _resolvePose(_scene.center(Offset.zero), _center, _fitScale);
  }

  ViewportPose? computeFocusTarget(Rect node, {bool preserveScale = false}) {
    if (!_hasGeometry || (preserveScale && isOverview)) return null;
    return _resolvePose(
      node.center,
      _center,
      preserveScale ? _scale : math.max(1, _scale),
    );
  }

  ViewportPose? computeDoubleTapTarget(Offset viewportPoint) {
    if (!_hasGeometry) return null;
    if (!isOverview && _scale >= 0.95) return computeFitTarget();
    final double targetScale =
        math.max(1.0, _scale * 1.6).clamp(_fitScale, _maxScale);
    return _resolvePose(sceneFromViewport(viewportPoint), _center, targetScale);
  }

  void setPose(double scale, Offset translation, {bool notify = true}) {
    if (!_hasGeometry) return;
    final double nextScale = scale.clamp(_fitScale, _maxScale);
    final Offset clamped = _clampTranslation(translation, nextScale);
    if (nextScale == _scale && clamped == _translation) return;
    _scale = nextScale;
    _translation = clamped;
    if (notify) notifyListeners();
  }

  void fit({bool notify = true}) {
    if (_hasGeometry) {
      _placeAnchor(_scene.center(Offset.zero), _center, _fitScale, notify: notify);
    }
  }

  void focus(Rect node, {bool preserveScale = false, bool notify = true}) {
    if (!_hasGeometry || (preserveScale && isOverview)) return;
    _placeAnchor(
      node.center, _center, preserveScale ? _scale : math.max(1, _scale),
      notify: notify,
    );
  }

  void zoomBy(double factor) {
    if (!_hasGeometry || !factor.isFinite || factor <= 0) return;
    _placeAnchor(sceneFromViewport(_center), _center, _scale * factor);
  }

  bool panBy(Offset delta) {
    if (!_hasGeometry || delta == Offset.zero) return false;
    final Offset previous = _translation;
    _placeAnchor(sceneFromViewport(_center), _center + delta, _scale);
    return _translation != previous;
  }

  void startGesture(Offset focal, int pointerCount) {
    if (_hasGeometry) _rebaseGesture(focal, 1, pointerCount);
  }

  void updateGesture(Offset focal, double gestureScale, int pointerCount) {
    if (!_hasGeometry || !gestureScale.isFinite || gestureScale <= 0) return;
    final Offset? anchor = _gestureAnchor;
    if (anchor == null || _gesturePointerCount != pointerCount) {
      _rebaseGesture(focal, gestureScale, pointerCount);
      return;
    }
    final double targetScale = pointerCount < 2
        ? _scale
        : _gestureStartScale * gestureScale / _gestureScaleBaseline;
    _placeAnchor(anchor, focal, targetScale);
    // If the camera hit the scene boundary, panning back can respond at once.
    _gestureAnchor = sceneFromViewport(focal);
  }

  void endGesture() {
    _gestureAnchor = null;
    _gesturePointerCount = null;
  }

  void _rebaseGesture(Offset focal, double gestureScale, int pointerCount) {
    _gestureAnchor = sceneFromViewport(focal);
    _gesturePointerCount = pointerCount;
    _gestureStartScale = _scale;
    _gestureScaleBaseline = gestureScale;
  }

  ViewportPose _resolvePose(
    Offset scenePoint,
    Offset viewportPoint,
    double requestedScale,
  ) {
    final double nextScale = requestedScale.clamp(_fitScale, _maxScale);
    final Offset raw = viewportPoint - scenePoint * nextScale;
    return (scale: nextScale, translation: _clampTranslation(raw, nextScale));
  }

  Offset _clampTranslation(Offset raw, double nextScale) {
    final bool zoomed = nextScale - _fitScale > _scaleTolerance;
    final double panMargin = zoomed
        ? math.max(_fitMargin, _viewport.shortestSide * 0.35)
        : _fitMargin;
    return Offset(
      _clampAxis(raw.dx, _viewport.width, _scene.width * nextScale, panMargin),
      _clampAxis(raw.dy, _viewport.height, _scene.height * nextScale, panMargin),
    );
  }

  void _placeAnchor(
    Offset scenePoint,
    Offset viewportPoint,
    double requestedScale, {
    bool notify = true,
  }) {
    final ViewportPose pose = _resolvePose(
      scenePoint,
      viewportPoint,
      requestedScale,
    );
    if (pose.scale == _scale && pose.translation == _translation) return;
    _scale = pose.scale;
    _translation = pose.translation;
    if (notify) notifyListeners();
  }

  static double _insetLength(double viewportLength) =>
      viewportLength - 2 * _axisMargin(viewportLength, _fitMargin);

  static double _axisMargin(double viewportLength, double requested) =>
      math.min(requested, math.max(0, (viewportLength - 1) / 2));

  static double _clampAxis(
    double offset,
    double viewportLength,
    double contentLength,
    double requestedMargin,
  ) {
    final double fitInset = _insetLength(viewportLength);
    if (contentLength <= fitInset && requestedMargin <= _fitMargin) {
      return (viewportLength - contentLength) / 2;
    }
    final double margin = _axisMargin(viewportLength, requestedMargin);
    final double minOffset = viewportLength - margin - contentLength;
    if (minOffset >= margin) {
      return (viewportLength - contentLength) / 2;
    }
    return offset.clamp(minOffset, margin);
  }
}
