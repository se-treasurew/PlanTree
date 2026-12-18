import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../widgets/linear_action_target.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';
import 'preview_label.dart';
import 'preview_viewport.dart';
import 'workspace_gestures.dart';

enum CanvasDetail {
  overview,
  standard,
  close;

  static CanvasDetail at(double zoom) => zoom < .55
      ? overview
      : zoom >= 1.35
      ? close
      : standard;
}

/// At a distant zoom the finger can cover several adjacent rows. The radius
/// stays in screen pixels, so the user never has to zoom in just to pick one.
Future<void> pickOverviewNode(
  BuildContext scene,
  WorkspaceTreeController c,
  CanvasSceneIndex index,
  Offset global,
  double zoom,
  ValueChanged<TreeDisplayNode> open,
) async {
  if (c.editor.dragCancelled || c.editor.panning || c.layout.dragging) return;
  final box = scene.findRenderObject()! as RenderBox;
  final point = box.globalToLocal(global);
  final mobile = Theme.of(scene).platform == TargetPlatform.android;
  final radius = (mobile ? 20 : 5) / zoom;
  final hits = <({TreeDisplayNode node, double distance})>[];
  final region = Rect.fromCircle(center: point, radius: radius);
  for (final card in index.cardsIn(region.sceneBounds)) {
    final bounds = Rect.fromLTWH(card.x, card.y, card.width, card.height);
    if (!bounds.inflate(radius).contains(point)) continue;
    if (c.editor.multi && !c.editor.accepts(card.node)) continue;
    hits.add((
      node: card.node,
      distance: (bounds.center - point).distanceSquared,
    ));
  }
  if (hits.isEmpty) return;
  hits.sort((a, b) => a.distance.compareTo(b.distance));
  final perspective = c.perspective;
  final id = hits.length == 1
      ? hits.single.node.nodeId
      : await showDialog<String>(
          context: scene,
          builder: (_) => _NearbyCards(
            controller: c,
            nodes: hits.map((item) => item.node).toList(),
          ),
        );
  if (id == null || !scene.mounted || c.perspective != perspective) return;
  final target = c.projection[id];
  if (target == null || c.projection.ancestors(id).any(c.folded.contains)) {
    return;
  }
  openWorkspaceNode(scene, c, target, () => open(target));
}

class _NearbyCards extends StatelessWidget {
  const _NearbyCards({required this.controller, required this.nodes});
  final WorkspaceTreeController controller;
  final List<TreeDisplayNode> nodes;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    return PlanningDialog(
      scroll: false,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.only(left: t.space4, right: t.space2),
              child: Row(
                children: [
                  Expanded(child: Text('选择附近的卡片', style: style.titleMedium)),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: '取消选择',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Divider(height: t.borderWidth, color: t.borderSubtle),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: nodes.length,
                itemBuilder: (_, i) {
                  final node = nodes[i];
                  final caption = PreviewLabel.forNode(
                    node,
                    controller.data.today,
                    t,
                  ).caption;
                  return LinearActionTarget(
                    key: ValueKey('near-${node.nodeId}'),
                    onTap: () => Navigator.pop(context, node.nodeId),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: t.space2,
                        horizontal: t.space4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            node.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            caption,
                            style: AppTheme.tabular(
                              style.bodySmall!.copyWith(color: t.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
