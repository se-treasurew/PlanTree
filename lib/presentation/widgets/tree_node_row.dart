import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import 'period_formatters.dart';
import 'task_tile_parts.dart';

/// Width-agnostic attribution tree node row reused across [RelationTreeDrawer]
/// and [TreeReviewView].
///
/// Always displays leading `[颗粒度 · 周期]` badge and marks hidden-view nodes
/// with muted styling + "视图已隐藏" label. Never renders progress roll-up bars.
class TreeNodeRow extends StatefulWidget {
  const TreeNodeRow({
    super.key,
    required this.node,
    required this.depth,
    this.isFocused = false,
    required this.onToggleDone,
    required this.onEdit,
    required this.onReparent,
    required this.onDelete,
  });

  final TaskTreeNode node;
  final int depth;
  final bool isFocused;
  final VoidCallback onToggleDone;
  final VoidCallback onEdit;
  final VoidCallback onReparent;
  final VoidCallback onDelete;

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

    return Padding(
      padding: EdgeInsets.only(left: widget.depth * 18.0, bottom: 4),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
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
              if (widget.depth > 0) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 6),
                  child: Container(
                    width: 8,
                    height: tokens.borderWidth,
                    color: tokens.borderStrong,
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: TaskStatusCheckbox(
                  status: task.status,
                  onTap: widget.onToggleDone,
                ),
              ),
              SizedBox(width: tokens.space2),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onEdit,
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
                          decoration: task.isDone || task.isCancelled
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                          decorationColor: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: tokens.space1),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (task.granularity != Granularity.year)
                    _TinyIconAction(
                      key: ValueKey<String>('tree_reparent_${task.id}'),
                      icon: Icons.drive_file_move_outlined,
                      tooltip: '重新挂载父任务',
                      onTap: widget.onReparent,
                    ),
                  _TinyIconAction(
                    key: ValueKey<String>('tree_delete_${task.id}'),
                    icon: Icons.delete_outline,
                    tooltip: '删除任务',
                    onTap: widget.onDelete,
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
