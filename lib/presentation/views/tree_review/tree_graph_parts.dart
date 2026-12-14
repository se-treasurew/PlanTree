import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../widgets/linear_surface_button.dart';

/// Compact pill badge used inside [TreeGraphNodeCard].
class TreeGraphBadge extends StatelessWidget {
  const TreeGraphBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.bordered = false,
  });

  final String label;
  final Color background, foreground;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: bordered
            ? Border.all(color: tokens.borderSubtle, width: tokens.borderWidth)
            : null,
      ),
      child: Text(
        label,
        style: AppTheme.tabular(
          Theme.of(context).textTheme.labelSmall!.copyWith(
                fontSize: 10.5,
                color: foreground,
              ),
        ),
      ),
    );
  }
}

/// Collapse indicator showing `+N` hidden descendants on collapsed parent cards.
class TreeGraphCollapseBadge extends StatelessWidget {
  const TreeGraphCollapseBadge({
    super.key,
    required this.isCollapsed,
    required this.hiddenCount,
  });

  final bool isCollapsed;
  final int hiddenCount;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: isCollapsed ? tokens.accentPrimary : tokens.bgCanvas,
        borderRadius: BorderRadius.circular(tokens.radiusSm),
        border: isCollapsed
            ? null
            : Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (isCollapsed)
            Text(
              '+$hiddenCount',
              style: AppTheme.tabular(
                Theme.of(context).textTheme.labelSmall!.copyWith(
                      fontSize: 10.5,
                      color: tokens.bgSurface,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          Icon(
            isCollapsed ? Icons.chevron_right : Icons.expand_more,
            size: 12,
            color: isCollapsed ? tokens.bgSurface : tokens.textSecondary,
          ),
        ],
      ),
    );
  }
}

/// Keep the hint within the space left by the fixed-size canvas controls.
class TreeCanvasControlsBar extends StatelessWidget {
  const TreeCanvasControlsBar({
    super.key,
    required this.onExpandAll,
    required this.onCollapseAll,
    required this.onZoomOut,
    required this.onResetZoom,
    required this.onZoomIn,
  });

  final VoidCallback onExpandAll, onCollapseAll, onZoomOut, onResetZoom, onZoomIn;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final controls = Container(
      key: const ValueKey<String>('tree_canvas_controls'),
      padding: EdgeInsets.all(tokens.space1),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          LinearSurfaceButton(
            key: const ValueKey<String>('tree_expand_all'),
            label: '全展',
            compact: true,
            tooltip: '展开全部子树',
            onTap: onExpandAll,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: const ValueKey<String>('tree_collapse_all'),
            label: '全折',
            compact: true,
            tooltip: '折叠全部子树',
            onTap: onCollapseAll,
          ),
          SizedBox(width: tokens.space2),
          LinearSurfaceButton(icon: Icons.remove, compact: true, tooltip: '缩小', onTap: onZoomOut),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(
            key: const ValueKey<String>('tree_reset_zoom'),
            label: '100%',
            compact: true,
            tooltip: '重置视图位置与缩放',
            onTap: onResetZoom,
          ),
          SizedBox(width: tokens.space1),
          LinearSurfaceButton(icon: Icons.add, compact: true, tooltip: '放大', onTap: onZoomIn),
        ],
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: tokens.space2,
      children: [const Flexible(child: TreeCanvasHintPill()), controls],
    );
  }
}

/// Subtle bottom-left interaction legend pill for [TreeGraphCanvas].
class TreeCanvasHintPill extends StatelessWidget {
  const TreeCanvasHintPill({super.key});

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return IgnorePointer(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 4),
        decoration: BoxDecoration(
          color: tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
        ),
        child: Wrap(
          spacing: tokens.space3,
          children: [
            for (final hint in const ['空白处右键新建', '右键拖动画布', '左键拖节点改挂（靠边滚动）', '滚轮缩放', '单击折叠'])
              Text(hint, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: tokens.textMuted)),
          ],
        ),
      ),
    );
  }
}

/// Computes per-tick canvas auto-pan delta when dragging a node near any edge
/// of the Target Tree viewport, skipping the top-center detach drop zone.
Offset computeTreeEdgePanDelta({
  required Offset cursor,
  required Size viewport,
  required bool hasParent,
  double edgeBand = 64.0,
  double maxSpeed = 14.0,
}) {
  if (viewport.isEmpty) return Offset.zero;
  double dx = 0.0;
  double dy = 0.0;
  if (cursor.dx < edgeBand) {
    dx = maxSpeed * ((edgeBand - cursor.dx) / edgeBand).clamp(0.0, 1.0);
  } else if (cursor.dx > viewport.width - edgeBand) {
    dx = -maxSpeed * ((cursor.dx - (viewport.width - edgeBand)) / edgeBand).clamp(0.0, 1.0);
  }
  final bool overDetachZone = hasParent &&
      cursor.dy < edgeBand &&
      (cursor.dx - viewport.width / 2).abs() < 150.0;
  if (cursor.dy < edgeBand && !overDetachZone) {
    dy = maxSpeed * ((edgeBand - cursor.dy) / edgeBand).clamp(0.0, 1.0);
  } else if (cursor.dy > viewport.height - edgeBand) {
    dy = -maxSpeed * ((cursor.dy - (viewport.height - edgeBand)) / edgeBand).clamp(0.0, 1.0);
  }
  return Offset(dx, dy);
}

/// Crisp 3px accent strips along actively auto-scrolling viewport edges.
class TreeEdgePanGlowOverlay extends StatelessWidget {
  const TreeEdgePanGlowOverlay({super.key, required this.activeDelta});

  final Offset activeDelta;

  @override
  Widget build(BuildContext context) {
    if (activeDelta == Offset.zero) return const SizedBox.shrink();
    final Color barColor = context.tokens.accentPrimary.withValues(alpha: 0.55);
    return IgnorePointer(
      child: Stack(
        children: <Widget>[
          if (activeDelta.dx > 0)
            Positioned(left: 0, top: 0, bottom: 0, width: 3, child: ColoredBox(color: barColor)),
          if (activeDelta.dx < 0)
            Positioned(right: 0, top: 0, bottom: 0, width: 3, child: ColoredBox(color: barColor)),
          if (activeDelta.dy > 0)
            Positioned(top: 0, left: 0, right: 0, height: 3, child: ColoredBox(color: barColor)),
          if (activeDelta.dy < 0)
            Positioned(bottom: 0, left: 0, right: 0, height: 3, child: ColoredBox(color: barColor)),
        ],
      ),
    );
  }
}
