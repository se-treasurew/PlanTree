import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import 'preview_controller.dart';
import 'preview_viewport.dart';
import 'workspace_edge_pan.dart';

/// The card wins the gesture arena. The viewport then owns the move until
/// release, even when panning replaces a dense marker layer with real cards.
class WorkspaceMoveSurface extends StatefulWidget {
  const WorkspaceMoveSurface({
    super.key,
    required this.controller,
    required this.camera,
    required this.index,
    required this.scale,
    required this.child,
  });

  final WorkspaceTreeController controller;
  final TransformationController camera;
  final CanvasSceneIndex index;
  final double scale;
  final Widget child;

  static void grab(BuildContext context, TreeDisplayNode node) {
    context.findAncestorStateOfType<_WorkspaceMoveSurfaceState>()?._begin(node);
  }

  @override
  State<WorkspaceMoveSurface> createState() => _WorkspaceMoveSurfaceState();
}

class _WorkspaceMoveSurfaceState extends State<WorkspaceMoveSurface>
    with SingleTickerProviderStateMixin {
  late final _pan = WorkspaceEdgePan(this, _scroll);
  WorkspaceTreeController get c => widget.controller;
  int? _pointer;
  late Offset _down;
  late Offset _point;
  Offset? _anchor;
  Matrix4? _startCamera;
  Matrix4? _lastPan;
  bool _touch = false;
  bool _moved = false;

  bool get _active =>
      _anchor != null &&
      !c.editor.dragCancelled &&
      c.layout.ready &&
      c.layout.motion.value != null;

  void _start(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _touch = event.kind != PointerDeviceKind.mouse;
    _down = _point = event.localPosition;
    _moved = false;
  }

  void _begin(TreeDisplayNode node) {
    if (_pointer == null || c.editor.dragCancelled || !c.layout.begin(node)) {
      return;
    }
    _anchor = widget.camera.toScene(_down);
    _startCamera = widget.camera.value.clone();
    // The pointer event crossing the slop precedes arena acceptance.
    _update();
  }

  void _update() {
    if (!_active) return _pan.stop();
    if (!_moved) {
      final distance = (_point - _down).distance;
      if (distance == 0 || (_touch && distance < 3)) return;
      _moved = true;
    }
    _position();
    _pan.track(_point, context.size!);
  }

  void _position() {
    final delta = (widget.camera.toScene(_point) - _anchor!) / widget.scale;
    c.layout.move(delta.dx, delta.dy);
  }

  bool _scroll(Offset delta) {
    if (!_active) return false;
    WorkspaceEdgePan.translate(widget.camera, delta);
    _lastPan = widget.camera.value;
    _position();
    return true;
  }

  void _end(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _pan.stop();
    _pointer = null;
    if (_anchor == null) return;
    final commit = _active && event is PointerUpEvent;
    _anchor = null;
    if (commit) {
      unawaited(c.layout.finish());
    } else {
      c.layout.cancel();
      // Cancelling a long drag can remove the only card on screen. Leave
      // deliberate zoom, rotation and any still-useful viewport untouched.
      if (identical(widget.camera.value, _lastPan)) {
        final window = widget.camera.sceneRect(context.size!);
        if (widget.index.cardsIn(window.sceneBounds).isEmpty) {
          widget.camera.value = _startCamera!;
        }
      }
    }
    _lastPan = _startCamera = null;
  }

  @override
  void dispose() {
    _pan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _start,
    onPointerMove: (event) {
      if (_pointer != event.pointer) return;
      _point = event.localPosition;
      if (_anchor != null) _update();
    },
    onPointerCancel: _end,
    onPointerUp: _end,
    child: widget.child,
  );
}
