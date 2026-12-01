import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'tree_graph_parts.dart';

/// Manages pan/zoom transform, right-click canvas panning (idle & mid-drag),
/// 60fps edge auto-scrolling during node drags, and context-menu suppression
/// for [TreeGraphCanvas].
class TreeGraphViewportController extends ChangeNotifier {
  static const double minScale = 0.25;
  static const double maxScale = 1.8;
  static const double boundaryMargin = 240.0;
  static const double rightPanSlop = 4.0;

  Offset _panOffset = Offset.zero;
  Offset _activeEdgePan = Offset.zero;
  double _scale = 1.0;

  Offset? _rightDownPos;
  Offset? _lastDragCursor;
  bool _isRightPanning = false;
  bool _midDragRightPanning = false;
  bool _suppressNextContextMenu = false;
  Timer? _edgePanTimer;

  Size _viewport = Size.zero;
  double _contentW = 0.0;
  double _contentH = 0.0;
  bool _isDraggingNode = false;
  bool _draggedHasParent = false;

  Offset get panOffset => _panOffset;
  Offset get activeEdgePan => _activeEdgePan;
  double get scale => _scale;

  Matrix4 get matrix => Matrix4.identity()
    ..translateByDouble(_panOffset.dx, _panOffset.dy, 0.0, 1.0)
    ..scaleByDouble(_scale, _scale, 1.0, 1.0);

  void updateBounds(Size viewport, double contentW, double contentH) {
    _viewport = viewport;
    _contentW = contentW;
    _contentH = contentH;
  }

  Offset _clamp(Offset raw) {
    final double minX = math.min(0.0, _viewport.width - _contentW * _scale) - boundaryMargin;
    final double minY = math.min(0.0, _viewport.height - _contentH * _scale) - boundaryMargin;
    return Offset(
      raw.dx.clamp(minX, boundaryMargin).toDouble(),
      raw.dy.clamp(minY, boundaryMargin).toDouble(),
    );
  }

  void panBy(Offset delta, {bool allowDuringDrag = false}) {
    if (_isDraggingNode && !allowDuringDrag) return;
    final Offset next = _clamp(_panOffset + delta);
    if (next != _panOffset) {
      _panOffset = next;
      notifyListeners();
    }
  }

  void zoomAround(double factor, Offset focalPoint) {
    final double nextScale = (_scale * factor).clamp(minScale, maxScale).toDouble();
    if ((nextScale - _scale).abs() < 0.0001) return;
    final Offset scenePoint = (focalPoint - _panOffset) / _scale;
    _scale = nextScale;
    _panOffset = _clamp(focalPoint - scenePoint * nextScale);
    notifyListeners();
  }

  void handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    zoomAround(math.exp(-event.scrollDelta.dy / 300.0), event.localPosition);
  }

  void reset() {
    _scale = 1.0;
    _panOffset = Offset.zero;
    notifyListeners();
  }

  void handlePointerDown(PointerDownEvent e) {
    if (!_isDraggingNode && (e.buttons & kSecondaryMouseButton) != 0) {
      _rightDownPos = e.localPosition;
      _isRightPanning = false;
      _suppressNextContextMenu = false;
    }
  }

  void handlePointerMove(PointerMoveEvent e) {
    if (_isDraggingNode) {
      _lastDragCursor = e.localPosition;
      if ((e.buttons & kSecondaryMouseButton) != 0) {
        _midDragRightPanning = true;
        panBy(e.delta, allowDuringDrag: true);
      } else {
        _midDragRightPanning = false;
      }
      return;
    }
    if (_rightDownPos != null && (e.buttons & kSecondaryMouseButton) != 0) {
      if (!_isRightPanning) {
        final Offset total = e.localPosition - _rightDownPos!;
        if (total.distance > rightPanSlop) {
          _isRightPanning = true;
          _suppressNextContextMenu = true;
          panBy(total);
        }
      } else {
        panBy(e.delta);
      }
    }
  }

  void handlePointerUpOrCancel() {
    _rightDownPos = null;
    _isRightPanning = false;
    _midDragRightPanning = false;
  }

  bool shouldSuppressContextMenu() {
    if (_isRightPanning) return true;
    if (_suppressNextContextMenu) {
      _suppressNextContextMenu = false;
      return true;
    }
    return false;
  }

  void beginNodeDrag({required bool hasParent}) {
    _isDraggingNode = true;
    _draggedHasParent = hasParent;
    _activeEdgePan = Offset.zero;
    _edgePanTimer?.cancel();
    _edgePanTimer = Timer.periodic(
      const Duration(milliseconds: 16),
      _tickEdgePan,
    );
  }

  void endNodeDrag() {
    _edgePanTimer?.cancel();
    _edgePanTimer = null;
    _isDraggingNode = false;
    _lastDragCursor = null;
    _midDragRightPanning = false;
    if (_activeEdgePan != Offset.zero) {
      _activeEdgePan = Offset.zero;
      notifyListeners();
    }
  }

  void _tickEdgePan(Timer _) {
    final Offset? cursor = _lastDragCursor;
    if (!_isDraggingNode || cursor == null || _midDragRightPanning) {
      if (_activeEdgePan != Offset.zero) {
        _activeEdgePan = Offset.zero;
        notifyListeners();
      }
      return;
    }
    final Offset delta = computeTreeEdgePanDelta(
      cursor: cursor,
      viewport: _viewport,
      hasParent: _draggedHasParent,
    );
    final Offset next = delta == Offset.zero ? _panOffset : _clamp(_panOffset + delta);
    final Offset effective = next != _panOffset ? delta : Offset.zero;
    if (next != _panOffset || effective != _activeEdgePan) {
      _panOffset = next;
      _activeEdgePan = effective;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _edgePanTimer?.cancel();
    super.dispose();
  }
}
