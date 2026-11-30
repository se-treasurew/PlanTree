import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import 'period_formatters.dart';
import 'task_context_menu.dart';
import 'task_tile_parts.dart';

/// Width-agnostic attribution tree node row reused across [RelationTreeDrawer]
/// and [TreeReviewView]'s list mode.
///
/// Supports optional subtree collapse/expand toggle and right-click context
/// menu. Never renders parent progress roll-up bars.
class TreeNodeRow extends StatefulWidget {
  const TreeNodeRow({
    super.key,
    required this.node,
    required this.depth,
    this.isFocused = false,
    this.isCollapsed = false,
    this.hiddenDescendantCount = 0,
    this.onToggleCollapse,
    required this.menuCallbacks,
  });

  final TaskTreeNode node;
  final int depth;
  final bool isFocused;
  final bool isCollapsed;
  final int hiddenDescendantCount;
  final VoidCallback? onToggleCollapse;
  final TaskContextMenuCallbacks menuCallbacks;

  @override
  State<TreeNodeRow> createState() => _TreeNodeRowState();
}

class _TreeNodeRowState extends State<TreeNodeRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem task = widget.node.task;
    final bool hidden = widget.node.isViewHidden;
    final bool muted = hidden || task.isDone || task.isCancelled;
    final bool hasChildren = widget.node.children.isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(left: widget.depth * 18.0, bottom: 4),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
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
              horizontal: tokens.space2,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: widget.isFocused
                  ? tokens.bgSelected
                  : (_hovered ? tokens.bgHover : tokens.bgSurface),
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                color: widget.isFocused
                    ? tokens.accentPrimary
                    : (_hovered ? tokens.borderSubtle : tokens.bgSurface),
                width: tokens.borderWidth,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (hasChildren && widget.onToggleCollapse != null)
                  GestureDetector(
                    key: ValueKey<String>('list_node_toggle_${task.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onToggleCollapse,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 1, right: 4),
                      child: Icon(
                        widget.isCollapsed
                            ? Icons.chevron_right
                            : Icons.expand_more,
                        size: 16,
                        color: tokens.textSecondary,
                      ),
                    ),
                  )
                else if (widget.depth > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 6),
                    child: Container(
                      width: 8,
                      height: tokens.borderWidth,
                      color: tokens.borderStrong,
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: TaskStatusCheckbox(
                    status: task.status,
                    onTap: () => widget.menuCallbacks.onToggleDone?.call(),
                  ),
                ),
                SizedBox(width: tokens.space2),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.menuCallbacks.onEdit,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Wrap(
                          spacing: tokens.space1,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            _Badge(
                              label: PeriodFormatters.formatPeriodBadge(
                                task.granularity,
                                task.periodKey,
                              ),
                              background: hidden
                                  ? tokens.bgCanvas
                                  : tokens.bgSelected,
                              foreground: hidden
                                  ? tokens.textMuted
                                  : tokens.accentPrimary,
                            ),
                            if (hidden)
                              _Badge(
                                label: '视图已隐藏',
                                background: tokens.bgCanvas,
                                foreground: tokens.textMuted,
                                bordered: true,
                              ),
                            if (widget.isCollapsed &&
                                widget.hiddenDescendantCount > 0)
                              _Badge(
                                label: '+${widget.hiddenDescendantCount} 子任务',
                                background: tokens.bgSelected,
                                foreground: tokens.accentPrimary,
                              ),
                            if (task.deferCount > 0)
                              _Badge(
                                label: '顺延 ${task.deferCount} 次',
                                background: tokens.semanticOverdueBg,
                                foreground: tokens.semanticOverdue,
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          task.title,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: widget.isFocused
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: muted ? tokens.textMuted : tokens.textPrimary,
                            decoration: (task.isDone || task.isCancelled)
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            decorationColor: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.menuCallbacks.onReparent != null &&
                    task.granularity.dbValue < 4) ...<Widget>[
                  SizedBox(width: tokens.space1),
                  _TinyIconAction(
                    key: ValueKey<String>('tree_reparent_${task.id}'),
                    icon: Icons.drive_file_move_outlined,
                    tooltip: '重新挂载父任务',
                    onTap: widget.menuCallbacks.onReparent!,
                  ),
                ],
                if (widget.menuCallbacks.onDelete != null)
                  _TinyIconAction(
                    key: ValueKey<String>('tree_delete_${task.id}'),
                    icon: Icons.delete_outline,
                    tooltip: '删除任务',
                    onTap: widget.menuCallbacks.onDelete!,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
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

class _TinyIconAction extends StatelessWidget {
  const _TinyIconAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(icon, size: 14, color: tokens.textSecondary),
          ),
        ),
      ),
    );
  }
}
