import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/services/canvas_layout_service.dart';
import 'preview_controller.dart';
import 'preview_viewport.dart';
import 'workspace_commands.dart';
import 'workspace_edge_pan.dart';
import 'workspace_links.dart';

class WorkspaceCanvasInput extends StatefulWidget {
  const WorkspaceCanvasInput({
    super.key,
    required this.controller,
    required this.camera,
    required this.index,
    required this.frame,
    this.grid,
    required this.child,
  });
  final PreviewController controller;
  final TransformationController camera;
  final CanvasSceneIndex index;
  final void Function(bool all) frame;
  final CustomPainter? grid;
  final Widget child;
  @override
  State<WorkspaceCanvasInput> createState() => _WorkspaceCanvasInputState();
}

class _WorkspaceCanvasInputState extends State<WorkspaceCanvasInput>
    with WidgetsBindingObserver {
  int? _pointer;
  Offset? _start;
  Rect? _box;
  bool _panning = false;
  bool _extend = false;
  bool _toggle = false;
  final _pointers = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() => _cancelGesture();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _cancelGesture();
  }

  void _cancelGesture() {
    final c = widget.controller;
    if (_pointers.isEmpty || c is! WorkspaceTreeController) return;
    if (c.editor.editing != null) return;
    c.editor.dragCancelled = true;
    c.layout.cancel();
    _pointers.forEach(GestureBinding.instance.cancelPointer);
    _clear();
  }

  @override
  void didUpdateWidget(WorkspaceCanvasInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final c = widget.controller;
    if (oldWidget.index != widget.index ||
        c is! WorkspaceTreeController ||
        !c.editor.multi) {
      _box = null;
      if (!_panning) _pointer = null;
    }
  }

  void _clear() {
    _pointer = null;
    _start = null;
    _panning = false;
    if (_box != null) setState(() => _box = null);
  }

  void _down(PointerDownEvent event, WorkspaceTreeController c) {
    _pointers.add(event.pointer);
    if (c.editor.editing != null) return;
    c.editor.focus.requestFocus();
    c.editor.dragCancelled = _pointers.length > 1;
    if (c.editor.dragCancelled) {
      if (c.draggingTask.value != null) {
        GestureBinding.instance.cancelPointer(_pointers.first);
      }
      c.layout.cancel();
      return;
    }
    if (event.kind != PointerDeviceKind.mouse || _pointer != null) return;
    final secondary =
        event.buttons == kSecondaryMouseButton ||
        event.buttons == kMiddleMouseButton;
    if (!secondary) {
      if (!c.editor.desktopSelecting || event.buttons != kPrimaryMouseButton) {
        return;
      }
      final origin = widget.camera.toScene(event.localPosition);
      if (widget.index.hit(origin.dx, origin.dy) != null) return;
    }
    _pointer = event.pointer;
    _panning = secondary;
    _start = event.localPosition;
    _toggle = HardwareKeyboard.instance.isControlPressed;
    _extend = HardwareKeyboard.instance.isShiftPressed;
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    if (_panning) {
      WorkspaceEdgePan.translate(widget.camera, event.localDelta);
    } else if ((event.localPosition - _start!).distance > 3 || _box != null) {
      setState(() => _box = Rect.fromPoints(_start!, event.localPosition));
    }
  }

  void _up(PointerUpEvent event, WorkspaceTreeController c) {
    _pointers.remove(event.pointer);
    if (_pointers.isEmpty) c.editor.endCanvasGesture();
    if (event.pointer != _pointer) return;
    final area = _box;
    if (area != null && c.editor.multi) {
      final rect = Rect.fromPoints(
        widget.camera.toScene(area.topLeft),
        widget.camera.toScene(area.bottomRight),
      );
      c.editor.box(
        [
          for (final n in widget.index.cardsIn(rect.sceneBounds))
            if (c.editor.accepts(n.node) &&
                rect.overlaps(Rect.fromLTWH(n.x, n.y, n.width, n.height)))
              n.node.nodeId,
        ],
        toggle: _toggle,
        extend: _extend,
      );
    }
    _clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (c is! WorkspaceTreeController) return widget.child;
    final t = context.tokens;
    final editor = c.editor;
    return TapRegion(
      onTapOutside: (_) {
        if (editor.focus.hasPrimaryFocus) editor.focus.unfocus();
      },
      child: Focus(
        focusNode: editor.focus,
        onFocusChange: (focused) {
          if (!focused && mounted) {
            _cancelGesture();
            editor.setPan(false);
          }
        },
        onKeyEvent: (_, event) {
          if (_pointers.isNotEmpty &&
              editor.focus.hasPrimaryFocus &&
              event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            _cancelGesture();
            return KeyEventResult.handled;
          }
          return canvasKey(
            context,
            c,
            event,
            frame: widget.frame,
            cancelDrag: _clear,
          );
        },
        child: MouseRegion(
          cursor: editor.panning
              ? SystemMouseCursors.grab
              : editor.multi
              ? SystemMouseCursors.precise
              : SystemMouseCursors.basic,
          child: Listener(
            key: const ValueKey('workspace-canvas'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _down(e, c),
            onPointerMove: _move,
            onPointerUp: (e) => _up(e, c),
            onPointerCancel: (e) {
              editor.dragCancelled = true;
              _pointers.remove(e.pointer);
              if (_pointers.isEmpty) c.editor.endCanvasGesture();
              c.layout.cancel();
              if (e.pointer == _pointer) _clear();
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.grid case final grid?)
                  CustomPaint(
                    key: const ValueKey('canvas-grid'),
                    painter: grid,
                  ),
                widget.child,
                if (c.layout.active &&
                    !c.byTime &&
                    !editor.multi &&
                    !editor.panning &&
                    editor.editing == null)
                  WorkspaceLinks(
                    controller: c,
                    camera: widget.camera,
                    index: widget.index,
                  ),
                if (_box case final rect?)
                  Positioned.fromRect(
                    rect: rect,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: const ValueKey('workspace-marquee'),
                        decoration: BoxDecoration(
                          color: t.accentPrimary.withValues(alpha: .1),
                          border: Border.all(
                            color: t.accentPrimary,
                            width: t.borderWidth,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
