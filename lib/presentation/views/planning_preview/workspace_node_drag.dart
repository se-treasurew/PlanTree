import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import 'preview_controller.dart';

/// Compete with the surrounding viewer only for a primary mouse drag or an
/// intentional touch hold. Touch panning and pinch zoom stay with the viewer.
class WorkspaceNodeDrag extends StatefulWidget {
  const WorkspaceNodeDrag({
    super.key,
    required this.controller,
    required TreeDisplayNode this.node,
    required this.camera,
    required this.scale,
    required this.child,
  }) : index = null;

  /// A single hit-tested gesture surface for the whole marker layer.
  const WorkspaceNodeDrag.markers({
    super.key,
    required this.controller,
    required CanvasSceneIndex this.index,
    required this.camera,
    required this.scale,
    required this.child,
  }) : node = null;

  final CanvasSceneIndex? index;
  final WorkspaceTreeController controller;
  final TreeDisplayNode? node;
  final TransformationController camera;
  final double scale;
  final Widget child;

  @override
  State<WorkspaceNodeDrag> createState() => _WorkspaceNodeDragState();
}

class _WorkspaceNodeDragState extends State<WorkspaceNodeDrag> {
  Offset? _start;
  double _scale = 1;
  bool _blocked = false;

  TreeDisplayNode? _hit(Offset global) {
    final point = (context.findRenderObject()! as RenderBox).globalToLocal(
      global,
    );
    return widget.index!
        .hit(point.dx, point.dy, raised: widget.controller.layout.selection)
        ?.node;
  }

  void _begin(Offset start) {
    final c = widget.controller;
    if (c.editor.dragCancelled) return;
    final node = widget.node ?? _hit(start);
    if (node == null) return;
    if (c.layout.locked(node.nodeId)) {
      if (!c.editor.multi) c.select(node);
      setState(() => _blocked = true);
      return;
    }
    if (!c.layout.begin(node)) return;
    _start = start;
    _scale = widget.camera.value.getMaxScaleOnAxis() * widget.scale;
  }

  void _move(Offset position, {bool held = false}) {
    final start = _start;
    if (start == null) return;
    final pixels = position - start;
    // A finger can drift slightly while holding the card. Apply the same
    // screen-space tolerance at every zoom and keep precise mouse movement.
    final delta = held && pixels.distance < 3 ? Offset.zero : pixels / _scale;
    widget.controller.layout.move(delta.dx, delta.dy);
  }

  void _finish() {
    if (_blocked) setState(() => _blocked = false);
    if (_start == null) return;
    _start = null;
    unawaited(widget.controller.layout.finish());
  }

  void _cancel() {
    if (_blocked) setState(() => _blocked = false);
    if (_start == null) return;
    _start = null;
    widget.controller.layout.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final layout = widget.controller.layout;
    final id = widget.node?.nodeId;
    final moving = layout.motion.value?.ids.contains(id) == true;
    final touch = Theme.of(context).platform == TargetPlatform.android;
    return MouseRegion(
      hitTestBehavior: HitTestBehavior.deferToChild,
      cursor: moving ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
      child: Listener(
        onPointerCancel: (_) => _cancel(),
        child: RawGestureDetector(
          behavior: id == null
              ? HitTestBehavior.deferToChild
              : HitTestBehavior.opaque,
          gestures: {
            PanGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
                  () => PanGestureRecognizer(
                    supportedDevices: touch
                        ? const {PointerDeviceKind.mouse}
                        : null,
                  ),
                  (pan) {
                    pan.dragStartBehavior = DragStartBehavior.down;
                    pan.onStart = (d) => _begin(d.globalPosition);
                    pan.onUpdate = (d) => _move(d.globalPosition);
                    pan.onEnd = (_) => _finish();
                    pan.onCancel = _cancel;
                  },
                ),
            if (touch)
              LongPressGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                    LongPressGestureRecognizer
                  >(
                    () => LongPressGestureRecognizer(
                      duration: const Duration(milliseconds: 300),
                      supportedDevices: const {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.stylus,
                      },
                    ),
                    (hold) {
                      hold.onLongPressStart = (d) => _begin(d.globalPosition);
                      hold.onLongPressMoveUpdate = (d) =>
                          _move(d.globalPosition, held: true);
                      hold.onLongPressEnd = (_) => _finish();
                      hold.onLongPressCancel = _cancel;
                    },
                  ),
          },
          child: id == null
              ? widget.child
              : DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(t.radiusMd),
                    border: moving
                        ? Border.all(
                            color: t.accentPrimary,
                            width: 2 * t.borderWidth,
                          )
                        : null,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    fit: StackFit.expand,
                    children: [
                      widget.child,
                      if (layout.locked(id))
                        Positioned(
                          top: -t.space1,
                          left: -t.space1,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              key: ValueKey('locked-$id'),
                              decoration: BoxDecoration(
                                color: t.bgSelected,
                                borderRadius: BorderRadius.circular(t.radiusSm),
                                border: Border.all(
                                  color: t.borderStrong,
                                  width: t.borderWidth,
                                ),
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(t.borderWidth * 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.lock,
                                      color: t.accentPrimary,
                                      size: 12,
                                      semanticLabel: '位置已锁定',
                                    ),
                                    if (_blocked)
                                      Text(
                                        '位置已锁定',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                  ],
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
