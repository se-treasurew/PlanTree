import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import 'preview_controller.dart';
import 'workspace_edit_workflow.dart';
import 'workspace_link_preview.dart';

typedef _Card = ForestNodeLayout<TreeDisplayNode>;

/// Ports are siblings of the viewer, so a wire cannot become a card move or
/// a pan. All pointer positions are local to this unscaled viewport.
class WorkspaceLinks extends StatefulWidget {
  const WorkspaceLinks({
    super.key,
    required this.controller,
    required this.camera,
    required this.layout,
  });

  final WorkspaceTreeController controller;
  final TransformationController camera;
  final ForestLayout<TreeDisplayNode> layout;

  @override
  State<WorkspaceLinks> createState() => _WorkspaceLinksState();
}

class _WorkspaceLinksState extends State<WorkspaceLinks>
    with SingleTickerProviderStateMixin {
  late final Ticker _pan = createTicker(_scroll);
  Duration _last = Duration.zero;
  _Card? get _source => c.layout.link.value;
  Offset _point = Offset.zero;
  WorkspaceTreeController get c => widget.controller;

  @override
  void dispose() {
    _pan.dispose();
    super.dispose();
  }

  Rect _bounds(_Card item) =>
      Rect.fromLTWH(item.x, item.y, item.width, item.height);

  Offset _port(_Card item) =>
      MatrixUtils.transformPoint(widget.camera.value, _bounds(item).centerLeft);

  _Card? _hit(Size size) {
    if (!size.contains(_point)) return null;
    final scene = widget.camera.toScene(_point);
    // Match PreviewScene's paint order, including the raised selection.
    _Card? hit;
    for (final card in widget.layout.nodes.reversed) {
      if (!_bounds(card).contains(scene)) continue;
      if (card.node.nodeId == c.selected?.nodeId) return card;
      hit ??= card;
    }
    return hit;
  }

  void _stopPan() {
    _pan.stop();
    _last = Duration.zero;
  }

  void _cancel() {
    _stopPan();
    c.layout.link.value = null;
  }

  void _track(_Card card, Offset global) {
    if (c.editor.dragCancelled || !c.layout.ready) return _cancel();
    final box = context.findRenderObject()! as RenderBox;
    c.layout.link.value = card;
    setState(() => _point = box.globalToLocal(global));
    final area = Offset.zero & box.size;
    if (!area.contains(_point) || area.deflate(32).contains(_point)) {
      _stopPan();
    } else if (!_pan.isActive) {
      _pan.start();
    }
  }

  void _scroll(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, .04);
    _last = elapsed;
    if (_source == null || c.editor.dragCancelled) return _cancel();
    final size = context.size!;
    if (!size.contains(_point)) return;
    double speed(double point, double edge) =>
        (point.clamp(32.0, math.max(32.0, edge - 32)) - point) * 12;
    final dx = speed(_point.dx, size.width);
    final dy = speed(_point.dy, size.height);
    if (dx == 0 && dy == 0) return;
    final next = widget.camera.value.clone();
    next.setEntry(0, 3, next.entry(0, 3) + dx * dt);
    next.setEntry(1, 3, next.entry(1, 3) + dy * dt);
    widget.camera.value = next;
  }

  void _finish() {
    final task = _source?.node.task;
    if (task == null) return;
    final target = _hit(context.size!);
    _cancel();
    if (target != null && !c.editor.dragCancelled) {
      unawaited(confirmGoalDrop(context, c, task, target.node));
    }
  }

  Iterable<_Card> _ports(Rect visible, TreeDisplayNode? selected) sync* {
    _Card? raised;
    for (final card in widget.layout.nodes) {
      if (card.node.task == null || !visible.contains(_port(card))) continue;
      if (card.node == selected) {
        raised = card;
      } else {
        yield card;
      }
    }
    if (raised != null) yield raised;
  }

  Widget _handle(_Card card, double zoom) {
    final t = context.tokens;
    final touch = Theme.of(context).platform == TargetPlatform.android;
    final diameter = math.min(
      touch ? t.touchTargetMin : 28.0,
      card.height * zoom * .9,
    );
    final icon = math.min(diameter, touch ? 20.0 : 16.0);
    final id = card.node.nodeId;
    const hint = '拖动更换上级，点击搜索上级';
    void search() {
      if (c.editor.suppressCardTap || !c.layout.ready) return;
      final task = card.node.task!;
      unawaited(runWorkspaceEdit(context, c, EditKind.reparent, only: task.id));
    }

    final button = MouseRegion(
      cursor: SystemMouseCursors.precise,
      child: Listener(
        onPointerCancel: (_) => _cancel(),
        child: GestureDetector(
          key: ValueKey('port-$id'),
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: search,
          onSecondaryTap: search,
          onPanStart: (d) => _track(card, d.globalPosition),
          onPanUpdate: (d) {
            if (_source == card) _track(card, d.globalPosition);
          },
          onPanCancel: _cancel,
          onPanEnd: (_) => _finish(),
          child: Center(
            child: Container(
              width: icon,
              height: icon,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t.bgSelected,
                border: Border.all(
                  color: t.accentPrimary,
                  width: t.borderWidth,
                ),
              ),
              child: Icon(Icons.link, color: t.accentPrimary, size: icon * .78),
            ),
          ),
        ),
      ),
    );
    return Positioned.fromRect(
      key: ValueKey('handle-$id'),
      rect: Rect.fromCenter(
        center: _port(card),
        width: diameter,
        height: diameter,
      ),
      child: touch
          ? Semantics(label: hint, button: true, child: button)
          : Tooltip(message: hint, child: button),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.camera,
        c.layout.motion,
        c.layout.link,
      ]),
      builder: (context, _) {
        if (c.layout.motion.value != null) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, bounds) {
            final zoom = widget.camera.value.getMaxScaleOnAxis();
            final visible = (Offset.zero & bounds.biggest).inflate(24);
            final source = _source;
            final target = source == null ? null : _hit(bounds.biggest);
            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                if (source == null) ...[
                  for (final card in _ports(visible, c.selected))
                    _handle(card, zoom),
                ] else ...[
                  _handle(source, zoom),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: WorkspaceLinkPreview(
                        data: c.data,
                        source: source.node.task!,
                        target: target?.node,
                        start: _port(source),
                        end: _point,
                        bounds: target == null
                            ? null
                            : MatrixUtils.transformRect(
                                widget.camera.value,
                                _bounds(target),
                              ),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}
