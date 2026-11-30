import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_tile_parts.dart';

/// Flat Linear tree-graph node card with click-to-toggle subtree collapse and
/// right-click context menu. Never renders parent progress roll-up bars.
class TreeGraphNodeCard extends StatefulWidget {
  const TreeGraphNodeCard({
    super.key,
    required this.layout,
    required this.onToggleCollapse,
    required this.menuCallbacks,
  });

  final TreeGraphNodeLayout layout;
  final VoidCallback onToggleCollapse;
  final TaskContextMenuCallbacks menuCallbacks;

  @override
  State<TreeGraphNodeCard> createState() => _TreeGraphNodeCardState();
}

class _TreeGraphNodeCardState extends State<TreeGraphNodeCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TreeGraphNodeLayout layout = widget.layout;
    final TaskItem task = layout.node.task;
    final bool hidden = layout.node.isViewHidden;
    final bool muted = hidden || task.isDone || task.isCancelled;

    final Color borderColor = layout.isCollapsed
        ? tokens.accentPrimary
        : (_hovered ? tokens.borderStrong : tokens.borderSubtle);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey<String>('graph_node_${task.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: layout.hasChildren
            ? widget.onToggleCollapse
            : widget.menuCallbacks.onEdit,
        onSecondaryTapUp: (TapUpDetails details) {
          showTaskContextMenu(
            context: context,
            globalPosition: details.globalPosition,
            task: task,
            callbacks: widget.menuCallbacks,
          );
        },
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space3,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: _hovered
                ? tokens.bgHover
                : (layout.isCollapsed ? tokens.bgSelected : tokens.bgSurface),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: borderColor,
              width: tokens.borderWidth,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Row(
                children: <Widget>[
                  _GraphBadge(
                    label: PeriodFormatters.formatPeriodBadge(
                      task.granularity,
                      task.periodKey,
                    ),
                    background: hidden ? tokens.bgCanvas : tokens.bgSelected,
                    foreground: hidden ? tokens.textMuted : tokens.accentPrimary,
                  ),
                  if (hidden) ...<Widget>[
                    SizedBox(width: tokens.space1),
                    _GraphBadge(
                      label: '视图已隐藏',
                      background: tokens.bgCanvas,
                      foreground: tokens.textMuted,
                      bordered: true,
                    ),
                  ],
                  const Spacer(),
                  if (layout.hasChildren)
                    _CollapseBadge(
                      key: ValueKey<String>('graph_node_badge_${task.id}'),
                      isCollapsed: layout.isCollapsed,
                      hiddenCount: layout.hiddenDescendantCount,
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: <Widget>[
                  TaskStatusCheckbox(
                    status: task.status,
                    onTap: () => widget.menuCallbacks.onToggleDone?.call(),
                  ),
                  SizedBox(width: tokens.space2),
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: muted ? tokens.textMuted : tokens.textPrimary,
                        decoration: (task.isDone || task.isCancelled)
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                        decorationColor: tokens.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CollapseBadge extends StatelessWidget {
  const _CollapseBadge({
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

class _GraphBadge extends StatelessWidget {
  const _GraphBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.bordered = false,
  });

  final String label;
  final Color background;
  final Color foreground;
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
