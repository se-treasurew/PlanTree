part of 'mobile_goal_tree_graph_scene.dart';

class _TreeDragOverlay extends StatelessWidget {
  const _TreeDragOverlay({required this.drag});

  final _TreeDragSession drag;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TreeGraphNodeLayout? target = drag.target;

    // The first pointer keeps its original hit path. Additional touches reach
    // the canvas listener without pressing the cards under the drag overlay.
    return AbsorbPointer(
      child: Stack(
        children: <Widget>[
          TreeEdgePanGlowOverlay(activeDelta: drag.panDelta),
          if (target != null)
            Positioned.fromRect(
              rect: Rect.fromPoints(
                drag.viewport.viewportFromScene(treeNodeBounds(target).topLeft),
                drag.viewport.viewportFromScene(
                  treeNodeBounds(target).bottomRight,
                ),
              ),
              child: DecoratedBox(
                key: ValueKey<String>(
                  'mobile_tree_drag_target_${target.node.task.id}',
                ),
                decoration: BoxDecoration(
                  color: tokens.accentPrimary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(
                    color: tokens.accentPrimary,
                    width: tokens.borderWidth * 2,
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _TreeDragGhostPosition(
                drag.pointer,
                tokens.space6,
                preferBelow:
                    drag.layout.orientation == TreeGraphOrientation.vertical,
              ),
              child: _TreeDragGhost(drag: drag),
            ),
          ),
        ],
      ),
    );
  }
}

class _TreeDragGhost extends StatelessWidget {
  const _TreeDragGhost({required this.drag});

  final _TreeDragSession drag;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem? parent = drag.target?.node.task;
    final String hint = switch (drag) {
      _TreeDragSession(overDetach: true) => '松开解除父节点关联',
      _TreeDragSession(crossesPeriod: true) => '松开跨周期挂载',
      _TreeDragSession(target: final TreeGraphNodeLayout _) => '松开挂载',
      _ => '拖到更粗粒度的任务上',
    };

    return DecoratedBox(
      key: const ValueKey<String>('mobile_tree_drag_feedback'),
      decoration: BoxDecoration(
        color: tokens.bgSelected,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.accentPrimary,
          width: tokens.borderWidth,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space2,
          vertical: tokens.space1,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              drag.sourceTask.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              parent == null
                  ? hint
                  : '$hint · ${parent.title}（${PeriodFormatters.formatPeriodBadge(parent.granularity, parent.periodKey)}）',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelSmall?.copyWith(
                color: tokens.accentPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Places the drag badge BELOW the finger in vertical trees so dragging a child
/// upward toward its parent never hides the parent row behind the badge.
class _TreeDragGhostPosition extends SingleChildLayoutDelegate {
  const _TreeDragGhostPosition(
    this.pointer,
    this.gap, {
    required this.preferBelow,
  });

  final Offset pointer;
  final double gap;
  final bool preferBelow;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.min(232, constraints.maxWidth - 16),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final double below = pointer.dy + gap;
    final double above = pointer.dy - childSize.height - gap;
    final double y;
    if (preferBelow) {
      y = below + childSize.height <= size.height ? below : above;
    } else {
      y = above >= 58 ? above : below;
    }
    return Offset(
      (pointer.dx - childSize.width / 2).clamp(
        8.0,
        math.max(8.0, size.width - childSize.width - 8.0),
      ),
      y.clamp(8.0, math.max(8.0, size.height - childSize.height - 8.0)),
    );
  }

  @override
  bool shouldRelayout(covariant _TreeDragGhostPosition oldDelegate) =>
      pointer != oldDelegate.pointer ||
      gap != oldDelegate.gap ||
      preferBelow != oldDelegate.preferBelow;
}
