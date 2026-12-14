import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/task_relation_service.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/period_range_tooltip.dart';
import '../../widgets/task_color_mark.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_tile_parts.dart';
import '../../widgets/threshold_draggable.dart';
import 'tree_drag_widgets.dart';
import 'tree_graph_parts.dart';

/// Flat Linear tree-graph node card with click-to-toggle subtree collapse,
/// right-click menu, hover week-range tooltip, and mind-map drag reparenting.
class TreeGraphNodeCard extends StatefulWidget {
  const TreeGraphNodeCard({
    super.key,
    required this.layout,
    required this.onToggleCollapse,
    required this.menuCallbacks,
    this.activeDraggingTask,
    this.dragCancelController,
    this.onDragStarted,
    this.onDragEnded,
    this.onDropHoverChanged,
    this.onAcceptDrop,
    this.shouldSuppressContextMenu,
  });

  final TreeGraphNodeLayout layout;
  final VoidCallback onToggleCollapse;
  final TaskContextMenuCallbacks menuCallbacks;
  final TaskItem? activeDraggingTask;
  final TimelineDragCancelController? dragCancelController;
  final ValueChanged<TaskItem>? onDragStarted;
  final VoidCallback? onDragEnded;
  final ValueChanged<TreeGraphNodeLayout?>? onDropHoverChanged;
  final void Function(TaskItem draggedTask, TaskItem targetParent)? onAcceptDrop;
  final bool Function()? shouldSuppressContextMenu;

  @override
  State<TreeGraphNodeCard> createState() => _TreeGraphNodeCardState();
}

class _TreeGraphNodeCardState extends State<TreeGraphNodeCard> {
  static const TaskRelationService _relationService = TaskRelationService();
  bool _hovered = false;
  bool _dropHovered = false;

  bool get _canBeDragged =>
      widget.layout.node.task.granularity != Granularity.year &&
      widget.dragCancelController != null &&
      widget.onAcceptDrop != null;

  bool _canAccept(TaskItem dragged) => _relationService.canReparentByDrag(
        draggedTask: dragged,
        targetParent: widget.layout.node.task,
      );

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TreeGraphNodeLayout layout = widget.layout;
    final TaskItem task = layout.node.task;
    final TaskItem? activeDrag = widget.activeDraggingTask;
    final bool isEligible = activeDrag != null && _canAccept(activeDrag);
    final bool dimForDrag =
        activeDrag != null && activeDrag.id != task.id && !isEligible;
    final bool isCrossPeriodDrop = activeDrag != null &&
        isEligible &&
        !_relationService.isParentPeriodMatching(
          childGranularity: activeDrag.granularity,
          childPeriodKey: activeDrag.periodKey,
          parent: task,
        );

    final Widget card = _buildCardSurface(
      tokens: tokens, textTheme: textTheme, layout: layout,
      task: task, isEligible: isEligible, isCrossPeriodDrop: isCrossPeriodDrop,
    );

    final Widget interactive = MouseRegion(
      cursor: _canBeDragged ? SystemMouseCursors.grab : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey<String>('graph_node_${task.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: layout.hasChildren ? widget.onToggleCollapse : widget.menuCallbacks.onEdit,
        onSecondaryTapUp: (TapUpDetails d) {
          if (widget.shouldSuppressContextMenu?.call() == true) return;
          showTaskContextMenu(
            context: context, globalPosition: d.globalPosition, task: task, callbacks: widget.menuCallbacks,
          );
        },
        child: dimForDrag ? Opacity(opacity: 0.42, child: card) : card,
      ),
    );

    final Widget draggable = _canBeDragged
        ? ThresholdDraggable<TreeNodeDragData>(
            dragSlop: 8.0,
            data: TreeNodeDragData(task: task, cancelController: widget.dragCancelController!),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            onDragStarted: () => widget.onDragStarted?.call(task),
            onDragEnd: (_) => widget.onDragEnded?.call(),
            feedback: Transform.translate(
              offset: const Offset(14, 14),
              child: TreeDragFeedbackCard(task: task),
            ),
            childWhenDragging: Opacity(opacity: 0.35, child: card),
            child: interactive,
          )
        : interactive;

    if (widget.onAcceptDrop == null) return draggable;

    return DragTarget<TreeNodeDragData>(
      key: ValueKey<String>('graph_drop_${task.id}'),
      onWillAcceptWithDetails: (DragTargetDetails<TreeNodeDragData> details) {
        final bool ok = !details.data.cancelController.isCancelled && _canAccept(details.data.task);
        if (ok && !_dropHovered) {
          setState(() => _dropHovered = true);
          widget.onDropHoverChanged?.call(layout);
        }
        return ok;
      },
      onLeave: (_) {
        if (_dropHovered) {
          setState(() => _dropHovered = false);
          widget.onDropHoverChanged?.call(null);
        }
      },
      onAcceptWithDetails: (DragTargetDetails<TreeNodeDragData> details) {
        if (_dropHovered) {
          setState(() => _dropHovered = false);
          widget.onDropHoverChanged?.call(null);
        }
        if (details.data.cancelController.consumeCancelled()) return;
        widget.onAcceptDrop!(details.data.task, task);
      },
      builder: (BuildContext _, _, _) => draggable,
    );
  }

  Widget _buildCardSurface({
    required AppTokens tokens,
    required TextTheme textTheme,
    required TreeGraphNodeLayout layout,
    required TaskItem task,
    required bool isEligible,
    required bool isCrossPeriodDrop,
  }) {
    final bool hidden = layout.node.isViewHidden;
    final bool muted = hidden || task.isDone || task.isCancelled;
    final Color bg = _dropHovered
        ? tokens.bgSelected
        : (_hovered ? tokens.bgHover : (layout.isCollapsed ? tokens.bgSelected : tokens.bgSurface));
    final Color borderColor = _dropHovered
        ? tokens.accentPrimary
        : (isEligible
            ? tokens.accentPrimary.withValues(alpha: 0.55)
            : (layout.isCollapsed ? tokens.accentPrimary : (_hovered ? tokens.borderStrong : tokens.borderSubtle)));

    return AnimatedContainer(
      duration: tokens.hoverDuration,
      padding: EdgeInsets.symmetric(horizontal: tokens.space3, vertical: tokens.space1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: borderColor, width: _dropHovered ? 2.0 : tokens.borderWidth),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Flexible(child: Row(
            spacing: tokens.space1,
            children: <Widget>[
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(mainAxisSize: MainAxisSize.min, spacing: tokens.space1, children: <Widget>[
                    PeriodRangeTooltip(
                      granularity: task.granularity, periodKey: task.periodKey,
                      child: TreeGraphBadge(
                        label: PeriodFormatters.formatPeriodBadge(task.granularity, task.periodKey),
                        background: hidden ? tokens.bgCanvas : tokens.bgSelected,
                        foreground: hidden ? tokens.textMuted : tokens.accentPrimary,
                      ),
                    ),
                    if (hidden)
                      TreeGraphBadge(label: '视图已隐藏', background: tokens.bgCanvas, foreground: tokens.textMuted, bordered: true),
                  ]),
                ),
              ),
              if (_dropHovered)
                TreeGraphBadge(
                  label: isCrossPeriodDrop ? '松开 · 跨周期' : '松开挂载',
                  background: tokens.accentPrimary,
                  foreground: tokens.bgSurface,
                )
              else if (layout.hasChildren)
                TreeGraphCollapseBadge(
                  key: ValueKey<String>('graph_node_badge_${task.id}'),
                  isCollapsed: layout.isCollapsed,
                  hiddenCount: layout.hiddenDescendantCount,
                ),
            ],
          )),
          SizedBox(height: tokens.space1),
          Row(
            children: <Widget>[
              if (_canBeDragged) ...<Widget>[
                Icon(
                  Icons.drag_indicator,
                  size: 13,
                  color: _hovered ? tokens.textSecondary : tokens.textMuted,
                ),
                const SizedBox(width: 3),
              ],
              TaskStatusCheckbox(status: task.status, onTap: () => widget.menuCallbacks.onToggleDone?.call()),
              SizedBox(width: tokens.space2),
              Expanded(
                child: TaskColorText(
                  task.title,
                  color: task.color,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: muted ? tokens.textMuted : tokens.textPrimary,
                    decoration: (task.isDone || task.isCancelled) ? TextDecoration.lineThrough : TextDecoration.none,
                    decorationColor: tokens.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
