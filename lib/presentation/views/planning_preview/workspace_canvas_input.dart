import 'package:flutter/gestures.dart'
    show
        GestureBinding,
        PointerDeviceKind,
        kMiddleMouseButton,
        kPrimaryMouseButton,
        kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../tree_review/tree_graph_canvas.dart';
import 'planning_editor.dart';
import 'preview_controller.dart';
import 'workspace_commands.dart';

class WorkspaceCanvasArea extends StatelessWidget {
  const WorkspaceCanvasArea({
    super.key,
    required this.controller,
    required this.child,
  });
  final PreviewController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c is! WorkspaceTreeController || !c.graph) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onSecondaryTapUp: (details) async {
        if (c.editor.multi) return;
        final scale = await showTreeCreateMenu(context, details.globalPosition);
        if (scale != null && context.mounted) {
          await openPlanningEditor(context, c, initialScale: scale);
        }
      },
      child: child,
    );
  }
}

/// Pointer coordinates stay in the viewport until release. Hit tests use the
/// inverse camera transform, including small zoom factors and negative pans.
class WorkspaceCanvasInput extends StatefulWidget {
  const WorkspaceCanvasInput({
    super.key,
    required this.controller,
    required this.camera,
    required this.layout,
    required this.frame,
    required this.child,
  });
  final PreviewController controller;
  final TransformationController camera;
  final ForestLayout<TreeDisplayNode> layout;
  final void Function(bool all) frame;
  final Widget child;
  @override
  State<WorkspaceCanvasInput> createState() => _WorkspaceCanvasInputState();
}

class _WorkspaceCanvasInputState extends State<WorkspaceCanvasInput> {
  int? _pointer;
  int? _activeMouse;
  Offset? _start;
  Rect? _box;
  bool _panning = false;
  bool _extend = false;
  bool _toggle = false;
  final _pointers = <int>{};

  @override
  void didUpdateWidget(WorkspaceCanvasInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final c = widget.controller;
    if (oldWidget.layout != widget.layout ||
        c is! WorkspaceTreeController ||
        !c.editor.multi) {
      _box = null;
      if (!_panning) _pointer = null;
    }
  }

  void _clear() {
    _activeMouse = null;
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
      c.layout.cancel();
      return;
    }
    if (event.kind != PointerDeviceKind.mouse || _pointer != null) return;
    _activeMouse = event.pointer;
    final secondary =
        event.buttons == kSecondaryMouseButton ||
        event.buttons == kMiddleMouseButton;
    if (!secondary) {
      if (!c.editor.desktopSelecting || event.buttons != kPrimaryMouseButton) {
        return;
      }
      final origin = widget.camera.toScene(event.localPosition);
      if (widget.layout.nodes.any(
        (n) => Rect.fromLTWH(n.x, n.y, n.width, n.height).contains(origin),
      )) {
        return;
      }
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
      final next = widget.camera.value.clone();
      next.setEntry(0, 3, next.entry(0, 3) + event.localDelta.dx);
      next.setEntry(1, 3, next.entry(1, 3) + event.localDelta.dy);
      widget.camera.value = next;
    } else if ((event.localPosition - _start!).distance > 3 || _box != null) {
      setState(() => _box = Rect.fromPoints(_start!, event.localPosition));
    }
  }

  void _up(PointerUpEvent event, WorkspaceTreeController c) {
    _pointers.remove(event.pointer);
    if (_pointers.isEmpty) c.editor.endCanvasGesture();
    if (event.pointer == _activeMouse) _activeMouse = null;
    if (event.pointer != _pointer) return;
    final area = _box;
    if (area != null && c.editor.multi) {
      final rect = Rect.fromPoints(
        widget.camera.toScene(area.topLeft),
        widget.camera.toScene(area.bottomRight),
      );
      c.editor.box(
        [
          for (final n in widget.layout.nodes)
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
            _clear();
            c.layout.cancel();
            editor.setPan(false);
          }
        },
        onKeyEvent: (_, event) {
          final pointer = _activeMouse;
          if (pointer != null &&
              editor.focus.hasPrimaryFocus &&
              event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape) {
            editor.dragCancelled = true;
            c.layout.cancel();
            GestureBinding.instance.cancelPointer(pointer);
            _clear();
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
              _pointers.remove(e.pointer);
              if (_pointers.isEmpty) c.editor.endCanvasGesture();
              c.layout.cancel();
              if (e.pointer == _pointer || e.pointer == _activeMouse) _clear();
            },
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.hardEdge,
              children: [
                widget.child,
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
