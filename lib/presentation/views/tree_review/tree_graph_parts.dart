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

/// Bottom-right expand/collapse/zoom control bar for [TreeGraphCanvas].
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
    return Container(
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
        child: Text(
          '按住节点拖至更粗粒度节点改挂 · 单击父节点折叠 · 右键菜单 · 拖空白平移',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: tokens.textMuted),
        ),
      ),
    );
  }
}
