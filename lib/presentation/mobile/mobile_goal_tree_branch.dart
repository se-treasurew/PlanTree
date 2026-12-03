import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../views/tree_review/tree_overview_filter.dart';
import 'mobile_goal_tree_node_row.dart';

/// Recursive mobile tree branch with indentation and a continuous guide line.
class MobileGoalTreeBranch extends StatefulWidget {
  const MobileGoalTreeBranch({
    super.key,
    required this.node,
    required this.today,
    required this.initiallyExpanded,
    this.expandDescendants = false,
    this.focusedTaskId,
    this.collapsedNodeIds,
    this.onToggleCollapse,
    this.onChooseParent,
    this.onAddChild,
  });

  final TaskTreeNode node;
  final DateTime today;

  /// Overview expands roots only; relation dialogs expand the whole subtree.
  final bool initiallyExpanded;
  final bool expandDescendants;
  final String? focusedTaskId;
  final Set<String>? collapsedNodeIds;
  final ValueChanged<String>? onToggleCollapse;
  final ValueChanged<TaskItem>? onChooseParent;
  final ValueChanged<TaskItem>? onAddChild;

  @override
  State<MobileGoalTreeBranch> createState() => _MobileGoalTreeBranchState();
}

class _MobileGoalTreeBranchState extends State<MobileGoalTreeBranch> {
  late bool _expanded = widget.initiallyExpanded || widget.expandDescendants;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TaskTreeNode node = widget.node;
    final DateTime anchor =
        node.task.granularity.tryParsePeriodRange(node.task.periodKey)?.start ??
        widget.today;
    final bool hasChildren = node.children.isNotEmpty;
    final bool collapsed =
        hasChildren &&
        (widget.collapsedNodeIds?.contains(node.task.id) ?? !_expanded);
    final Widget row = MobileGoalTreeNodeRow(
      node: node,
      anchorDate: anchor,
      today: widget.today,
      focused: node.task.id == widget.focusedTaskId,
      isCollapsed: collapsed,
      hiddenDescendantCount: collapsed ? countTreeDescendants(node) : 0,
      onChooseParent: widget.onChooseParent,
      onAddChild: widget.onAddChild,
      onToggleCollapse: hasChildren
          ? () {
              if (widget.onToggleCollapse != null) {
                widget.onToggleCollapse!(node.task.id);
              } else {
                setState(() => _expanded = !_expanded);
              }
            }
          : null,
    );
    if (!hasChildren) return row;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        row,
        if (!collapsed)
          Padding(
            padding: EdgeInsets.only(left: tokens.space3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: tokens.borderSubtle,
                    width: tokens.borderWidth,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final TaskTreeNode child in node.children)
                    MobileGoalTreeBranch(
                      key: ValueKey<String>(child.task.id),
                      node: child,
                      today: widget.today,
                      initiallyExpanded: widget.expandDescendants,
                      expandDescendants: widget.expandDescendants,
                      focusedTaskId: widget.focusedTaskId,
                      collapsedNodeIds: widget.collapsedNodeIds,
                      onToggleCollapse: widget.onToggleCollapse,
                      onChooseParent: widget.onChooseParent,
                      onAddChild: widget.onAddChild,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
