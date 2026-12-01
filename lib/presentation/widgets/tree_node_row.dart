import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../../domain/services/task_relation_service.dart';
import '../views/tree_review/tree_drag_widgets.dart';
import '../views/tree_review/tree_graph_parts.dart';
import 'period_formatters.dart';
import 'period_range_tooltip.dart';
import 'task_context_menu.dart';
import 'task_tile_parts.dart';
import 'threshold_draggable.dart';

/// Width-agnostic attribution tree node row reused across [RelationTreeDrawer]
/// and [TreeReviewView]'s list mode, with optional drag-to-reparent support.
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
    this.dragCancelController,
    this.onDragStarted,
    this.onDragEnded,
    this.onAcceptDrop,
  });

  final TaskTreeNode node;
  final int depth;
  final bool isFocused, isCollapsed;
  final int hiddenDescendantCount;
  final VoidCallback? onToggleCollapse;
  final TaskContextMenuCallbacks menuCallbacks;
  final TimelineDragCancelController? dragCancelController;
  final ValueChanged<TaskItem>? onDragStarted;
  final VoidCallback? onDragEnded;
  final void Function(TaskItem draggedTask, TaskItem targetParent)? onAcceptDrop;

  @override
  State<TreeNodeRow> createState() => _TreeNodeRowState();
}

class _TreeNodeRowState extends State<TreeNodeRow> {
  static const TaskRelationService _relationService = TaskRelationService();
  bool _hovered = false;
  bool _dropHovered = false;

  bool get _canDrag =>
      widget.node.task.granularity != Granularity.year &&
      widget.dragCancelController != null &&
      widget.onAcceptDrop != null;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TaskItem task = widget.node.task;
    final bool hidden = widget.node.isViewHidden;
    final bool muted = hidden || task.isDone || task.isCancelled;
    final bool hasChildren = widget.node.children.isNotEmpty;

    final Widget surface = AnimatedContainer(
      duration: tokens.hoverDuration,
      padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 6),
      decoration: BoxDecoration(
        color: _dropHovered || widget.isFocused
            ? tokens.bgSelected
            : (_hovered ? tokens.bgHover : tokens.bgSurface),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: _dropHovered || widget.isFocused
              ? tokens.accentPrimary
              : (_hovered ? tokens.borderSubtle : tokens.bgSurface),
          width: _dropHovered ? 1.5 : tokens.borderWidth,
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
                  widget.isCollapsed ? Icons.chevron_right : Icons.expand_more,
                  size: 16,
                  color: tokens.textSecondary,
                ),
              ),
            )
          else if (widget.depth > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 6),
              child: Container(width: 8, height: tokens.borderWidth, color: tokens.borderStrong),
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
                      PeriodRangeTooltip(
                        granularity: task.granularity,
                        periodKey: task.periodKey,
                        child: TreeGraphBadge(
                          label: PeriodFormatters.formatPeriodBadge(task.granularity, task.periodKey),
                          background: hidden ? tokens.bgCanvas : tokens.bgSelected,
                          foreground: hidden ? tokens.textMuted : tokens.accentPrimary,
                        ),
                      ),
                      if (hidden) TreeGraphBadge(label: '视图已隐藏', background: tokens.bgCanvas, foreground: tokens.textMuted, bordered: true),
                      if (widget.isCollapsed && widget.hiddenDescendantCount > 0)
                        TreeGraphBadge(label: '+${widget.hiddenDescendantCount} 子任务', background: tokens.bgSelected, foreground: tokens.accentPrimary),
                      if (task.deferCount > 0)
                        TreeGraphBadge(label: '顺延 ${task.deferCount} 次', background: tokens.semanticOverdueBg, foreground: tokens.semanticOverdue),
                      if (_dropHovered)
                        TreeGraphBadge(label: '松开挂载至此', background: tokens.accentPrimary, foreground: tokens.bgSurface),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    task.title,
                    style: textTheme.bodyMedium?.copyWith(
                      fontWeight: widget.isFocused ? FontWeight.w600 : FontWeight.w500,
                      color: muted ? tokens.textMuted : tokens.textPrimary,
                      decoration: (task.isDone || task.isCancelled) ? TextDecoration.lineThrough : TextDecoration.none,
                      decorationColor: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.menuCallbacks.onReparent != null && task.granularity.dbValue < 4) ...<Widget>[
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
    );

    Widget interactive = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (TapUpDetails d) => showTaskContextMenu(
          context: context, globalPosition: d.globalPosition, task: task, callbacks: widget.menuCallbacks,
        ),
        child: surface,
      ),
    );

    if (_canDrag) {
      interactive = ThresholdDraggable<TreeNodeDragData>(
        dragSlop: 8.0,
        data: TreeNodeDragData(task: task, cancelController: widget.dragCancelController!),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: () => widget.onDragStarted?.call(task),
        onDragEnd: (_) => widget.onDragEnded?.call(),
        feedback: TreeDragFeedbackCard(task: task),
        childWhenDragging: Opacity(opacity: 0.35, child: surface),
        child: interactive,
      );
    }

    if (widget.onAcceptDrop != null) {
      final Widget dropChild = interactive;
      interactive = DragTarget<TreeNodeDragData>(
        onWillAcceptWithDetails: (DragTargetDetails<TreeNodeDragData> d) {
          final bool ok = !d.data.cancelController.isCancelled &&
              _relationService.canReparentByDrag(draggedTask: d.data.task, targetParent: task);
          if (ok && !_dropHovered) setState(() => _dropHovered = true);
          return ok;
        },
        onLeave: (_) { if (_dropHovered) setState(() => _dropHovered = false); },
        onAcceptWithDetails: (DragTargetDetails<TreeNodeDragData> d) {
          if (_dropHovered) setState(() => _dropHovered = false);
          if (d.data.cancelController.consumeCancelled()) return;
          widget.onAcceptDrop!(d.data.task, task);
        },
        builder: (BuildContext _, _, _) => dropChild,
      );
    }

    return Padding(
      padding: EdgeInsets.only(left: widget.depth * 18.0, bottom: 4),
      child: interactive,
    );
  }
}

class _TinyIconAction extends StatelessWidget {
  const _TinyIconAction({super.key, required this.icon, required this.tooltip, required this.onTap});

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
          child: Padding(padding: const EdgeInsets.all(4), child: Icon(icon, size: 14, color: tokens.textSecondary)),
        ),
      ),
    );
  }
}
