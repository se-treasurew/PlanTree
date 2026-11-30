import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_tree_node.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/reparent_task_dialog.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_workflow_helper.dart';
import '../../widgets/tree_node_row.dart';
import 'tree_graph_canvas.dart';
import 'tree_review_header.dart';

/// Full-workspace attribution tree overview supporting switching between the
/// interactive visual Tree Graph mode and the classic indented List mode.
class TreeReviewView extends ConsumerWidget {
  const TreeReviewView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
    final TreeOverviewMode mode = ref.watch(treeOverviewModeProvider);
    final TreeGraphOrientation orientation =
        ref.watch(treeGraphOrientationProvider);
    final TreeOverviewFilter filter = ref.watch(treeOverviewFilterProvider);
    final Set<String> collapsedIds = ref.watch(collapsedTreeNodeIdsProvider);
    final TreeGraphLayoutService layoutService =
        ref.watch(treeGraphLayoutServiceProvider);
    final List<TaskTreeNode> forest =
        _applyFilter(ref.watch(taskForestProvider), filter);
    final int totalVisibleNodes = _countNodes(forest);

    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: selectedDate,
      today: today,
    );

    Future<void> handleReparent(TaskItem task) async {
      final List<TaskItem> allLive =
          ref.read(allLiveTasksProvider).value ?? const <TaskItem>[];
      final ReparentChoice? choice = await showReparentTaskDialog(
        context,
        task: task,
        allLiveTasks: allLive,
      );
      if (choice == null) return;
      await workflow.runAction(
        () => actions.reparentTask(task.id, choice.parentId),
        successMessage: choice.parentId == null ? '已设为独立根节点' : '已更新父任务挂载',
      );
    }

    TaskContextMenuCallbacks menuFor(
      TaskTreeNode node, {
      required bool isCollapsed,
    }) {
      return workflow.buildMenuCallbacks(
        node.task,
        onReparent: () => handleReparent(node.task),
        isSubtreeCollapsed: isCollapsed,
        onToggleSubtree: node.children.isEmpty
            ? null
            : () => ref
                .read(collapsedTreeNodeIdsProvider.notifier)
                .toggle(node.task.id),
      );
    }

    List<Widget> buildListRows(TaskTreeNode node, int depth) {
      final bool isCollapsed =
          node.children.isNotEmpty && collapsedIds.contains(node.task.id);
      final List<Widget> widgets = <Widget>[
        TreeNodeRow(
          key: ValueKey<String>('overview_node_${node.task.id}'),
          node: node,
          depth: depth,
          isCollapsed: isCollapsed,
          hiddenDescendantCount: isCollapsed ? _countDescendants(node) : 0,
          onToggleCollapse: node.children.isEmpty
              ? null
              : () => ref
                  .read(collapsedTreeNodeIdsProvider.notifier)
                  .toggle(node.task.id),
          menuCallbacks: menuFor(node, isCollapsed: isCollapsed),
        ),
      ];
      if (!isCollapsed) {
        for (final TaskTreeNode child in node.children) {
          widgets.addAll(buildListRows(child, depth + 1));
        }
      }
      return widgets;
    }

    return ColoredBox(
      color: tokens.bgSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TreeReviewHeaderBar(
            totalNodes: totalVisibleNodes,
            mode: mode,
            orientation: orientation,
            filter: filter,
            onSelectMode: (TreeOverviewMode m) =>
                ref.read(treeOverviewModeProvider.notifier).select(m),
            onToggleOrientation: () =>
                ref.read(treeGraphOrientationProvider.notifier).toggle(),
            onSelectFilter: (TreeOverviewFilter f) =>
                ref.read(treeOverviewFilterProvider.notifier).select(f),
            onCreateTask: () => workflow.openCreateDialog(
              initialGranularity: Granularity.year,
            ),
          ),
          Expanded(
            child: forest.isEmpty
                ? _EmptyTreeState(tokens: tokens, textTheme: textTheme)
                : (mode == TreeOverviewMode.graph
                    ? TreeGraphCanvas(
                        forest: forest,
                        collapsedIds: collapsedIds,
                        orientation: orientation,
                        layoutService: layoutService,
                        onToggleCollapse: (String id) => ref
                            .read(collapsedTreeNodeIdsProvider.notifier)
                            .toggle(id),
                        onExpandAll: () => ref
                            .read(collapsedTreeNodeIdsProvider.notifier)
                            .expandAll(),
                        onCollapseAll: () => ref
                            .read(collapsedTreeNodeIdsProvider.notifier)
                            .collapseAll(
                              layoutService.collectExpandableIds(forest),
                            ),
                        buildMenuCallbacks: (TreeGraphNodeLayout item) =>
                            menuFor(item.node, isCollapsed: item.isCollapsed),
                      )
                    : ListView.separated(
                        key: const ValueKey<String>('tree_list_view'),
                        padding: EdgeInsets.all(tokens.space4),
                        itemCount: forest.length,
                        separatorBuilder: (BuildContext _, int _) =>
                            SizedBox(height: tokens.space3),
                        itemBuilder: (BuildContext _, int index) => Container(
                          padding: EdgeInsets.all(tokens.space3),
                          decoration: BoxDecoration(
                            color: tokens.bgCanvas,
                            borderRadius: BorderRadius.circular(tokens.radiusMd),
                            border: Border.all(
                              color: tokens.borderSubtle,
                              width: tokens.borderWidth,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: buildListRows(forest[index], 0),
                          ),
                        ),
                      )),
          ),
        ],
      ),
    );
  }

  static List<TaskTreeNode> _applyFilter(
    List<TaskTreeNode> forest,
    TreeOverviewFilter filter,
  ) {
    return switch (filter) {
      TreeOverviewFilter.all => forest,
      TreeOverviewFilter.linkedOnly =>
        forest.where((TaskTreeNode n) => n.children.isNotEmpty).toList(),
      TreeOverviewFilter.todoOnly =>
        forest.map(_pruneNonTodo).whereType<TaskTreeNode>().toList(),
    };
  }

  static TaskTreeNode? _pruneNonTodo(TaskTreeNode node) {
    final List<TaskTreeNode> kept =
        node.children.map(_pruneNonTodo).whereType<TaskTreeNode>().toList();
    if (!node.task.isTodo && kept.isEmpty) return null;
    return TaskTreeNode(
      task: node.task,
      isViewHidden: node.isViewHidden,
      children: kept,
    );
  }

  static int _countNodes(List<TaskTreeNode> nodes) =>
      nodes.fold(0, (int s, TaskTreeNode n) => s + 1 + _countNodes(n.children));

  static int _countDescendants(TaskTreeNode node) => _countNodes(node.children);
}

class _EmptyTreeState extends StatelessWidget {
  const _EmptyTreeState({required this.tokens, required this.textTheme});

  final AppTokens tokens;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.account_tree_outlined, size: 28, color: tokens.textMuted),
          SizedBox(height: tokens.space2),
          Text(
            '暂无符合条件的任务节点',
            style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
          ),
          SizedBox(height: tokens.space1),
          Text(
            '跨级关联（如 日 → 月 → 年）将在此以树形图呈现，用于目标归因与复盘',
            style: textTheme.labelSmall?.copyWith(color: tokens.textMuted),
          ),
        ],
      ),
    );
  }
}
