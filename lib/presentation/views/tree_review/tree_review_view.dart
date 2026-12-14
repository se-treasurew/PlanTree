import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_tree_node.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/reparent_task_dialog.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_workflow_helper.dart';
import '../../widgets/threshold_draggable.dart';
import '../../widgets/tree_node_row.dart';
import 'tree_drag_widgets.dart';
import 'tree_filter_period.dart';
import 'tree_graph_canvas.dart';
import 'tree_overview_filter.dart';
import 'tree_review_header.dart';

/// Full-workspace attribution tree overview supporting visual Tree Graph mode
/// and indented List mode, both with mind-map drag-to-reparent & Undo.
class TreeReviewView extends ConsumerStatefulWidget {
  const TreeReviewView({super.key});

  @override
  ConsumerState<TreeReviewView> createState() => _TreeReviewViewState();
}

class _TreeReviewViewState extends ConsumerState<TreeReviewView> {
  final TimelineDragCancelController _listDragCancel =
      TimelineDragCancelController();
  TaskItem? _listDraggingTask;

  @override
  void dispose() {
    _listDragCancel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final DateTime today = ref.watch(localCalendarDayProvider);
    final TreeOverviewMode mode = ref.watch(treeOverviewModeProvider);
    final TreeGraphOrientation orientation = ref.watch(treeGraphOrientationProvider);
    final TreeOverviewFilter filter = ref.watch(treeOverviewFilterProvider);
    final Set<String> collapsedIds = ref.watch(collapsedTreeNodeIdsProvider);
    final TreeGraphLayoutService layoutService = ref.watch(treeGraphLayoutServiceProvider);
    final (:nodes, :matchCount) = ref.watch(filteredTaskForestProvider);
    final String emptyHint = filter == TreeOverviewFilter.deferred
        ? '可以更换日期，或切换到全部节点'
        : mode == TreeOverviewMode.graph
        ? '在空白处右键新建年、月、周、日任务'
        : '跨级关联（如 日 → 月 → 年）将在此以树形图呈现，用于目标归因与复盘';
    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context, ref: ref, anchorDate: selectedDate, today: today,
    );

    Future<void> createOnCanvas(TapUpDetails details) async {
      final Granularity? choice = await showTreeCreateMenu(context, details.globalPosition);
      if (choice == null || !context.mounted) return;
      await workflow.openCreateDialog(initialGranularity: choice);
    }

    Future<void> handleReparentDialog(TaskItem task) async {
      final allLive = ref.read(allLiveTasksProvider).value ?? const <TaskItem>[];
      final ReparentChoice? choice = await showReparentTaskDialog(
        context, task: task, allLiveTasks: allLive,
      );
      if (choice == null || !context.mounted || choice.parentId == task.parentId) return;
      await workflow.runAction(
        () => actions.reparentTask(
          task.id,
          choice.parentId,
          expectedParentId: task.parentId,
        ),
        successMessage: choice.parentId == null ? '已设为独立根节点' : '已更新父任务挂载',
      );
    }

    Future<void> handleDragReparent(TaskItem child, TaskItem? newParent) async {
      if (child.parentId == newParent?.id) return;
      final String? previousParentId = child.parentId;
      final String? newParentId = newParent?.id;
      final String message = newParent == null
          ? '已将「${child.title}」设为独立根节点'
          : '已将「${child.title}」挂载至「${newParent.title}」';
      await workflow.runAction(
        () async {
          await actions.reparentTask(
            child.id,
            newParentId,
            expectedParentId: previousParentId,
          );
          if (context.mounted && newParentId != null) {
            ref.read(collapsedTreeNodeIdsProvider.notifier).expand(newParentId);
          }
        },
        successMessage: message,
        actionLabel: '撤销',
        onAction: () {
          if (!context.mounted) return;
          unawaited(workflow.runAction(
            () => actions.reparentTask(
              child.id,
              previousParentId,
              expectedParentId: newParentId,
            ),
            successMessage: '已撤销挂载调整',
          ));
        },
      );
    }

    TaskContextMenuCallbacks menuFor(TaskTreeNode node, {required bool isCollapsed}) {
      return workflow.buildMenuCallbacks(
        node.task,
        onReparent: () => handleReparentDialog(node.task),
        isSubtreeCollapsed: isCollapsed,
        onToggleSubtree: node.children.isEmpty
            ? null
            : () => ref.read(collapsedTreeNodeIdsProvider.notifier).toggle(node.task.id),
      );
    }

    List<Widget> buildListRows(TaskTreeNode node, int depth) {
      final bool isCollapsed =
          node.children.isNotEmpty && collapsedIds.contains(node.task.id);
      return <Widget>[
        TreeNodeRow(
          key: ValueKey<String>('overview_node_${node.task.id}'),
          node: node,
          depth: depth,
          isCollapsed: isCollapsed,
          hiddenDescendantCount: isCollapsed ? countTreeDescendants(node) : 0,
          onToggleCollapse: node.children.isEmpty
              ? null
              : () => ref.read(collapsedTreeNodeIdsProvider.notifier).toggle(node.task.id),
          menuCallbacks: menuFor(node, isCollapsed: isCollapsed),
          dragCancelController: _listDragCancel,
          onDragStarted: (TaskItem task) {
            _listDragCancel.beginDrag(
              onCancelled: () { if (mounted) setState(() => _listDraggingTask = null); },
            );
            setState(() => _listDraggingTask = task);
          },
          onDragEnded: () {
            _listDragCancel.endDrag();
            if (mounted) setState(() => _listDraggingTask = null);
          },
          onAcceptDrop: (TaskItem c, TaskItem p) => unawaited(handleDragReparent(c, p)),
        ),
        if (!isCollapsed)
          for (final TaskTreeNode child in node.children) ...buildListRows(child, depth + 1),
      ];
    }

    return ColoredBox(
      color: tokens.bgSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TreeReviewHeaderBar(
            totalNodes: matchCount ?? countTreeNodes(nodes),
            mode: mode,
            orientation: orientation,
            filter: filter,
            onSelectMode: (TreeOverviewMode m) => ref.read(treeOverviewModeProvider.notifier).select(m),
            onToggleOrientation: () => ref.read(treeGraphOrientationProvider.notifier).toggle(),
            onSelectFilter: (TreeOverviewFilter f) => ref.read(treeOverviewFilterProvider.notifier).select(f),
            onCreateTask: () => workflow.openCreateDialog(initialGranularity: Granularity.year),
          ),
          if (filter == TreeOverviewFilter.deferred) const TreeFilterPeriod(),
          Expanded(
            key: ValueKey(ref.watch(treePeriodScopeProvider)),
            child: nodes.isEmpty
                ? GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onSecondaryTapUp: mode == TreeOverviewMode.graph ? createOnCanvas : null,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(Icons.account_tree_outlined, size: 28, color: tokens.textMuted),
                        SizedBox(height: tokens.space2),
                        Text('暂无符合条件的任务节点', style: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary)),
                        SizedBox(height: tokens.space1),
                        Text(emptyHint, style: textTheme.labelSmall?.copyWith(color: tokens.textMuted)),
                      ],
                    ),
                  )
                : (mode == TreeOverviewMode.graph
                    ? TreeGraphCanvas(
                        forest: nodes,
                        collapsedIds: collapsedIds,
                        orientation: orientation,
                        layoutService: layoutService,
                        onBlankSecondaryTapUp: createOnCanvas,
                        onToggleCollapse: (String id) => ref.read(collapsedTreeNodeIdsProvider.notifier).toggle(id),
                        onExpandAll: () => ref.read(collapsedTreeNodeIdsProvider.notifier).expandAll(),
                        onCollapseAll: () => ref.read(collapsedTreeNodeIdsProvider.notifier).collapseAll(
                          layoutService.collectExpandableIds(nodes),
                        ),
                        buildMenuCallbacks: (TreeGraphNodeLayout item) =>
                            menuFor(item.node, isCollapsed: item.isCollapsed),
                        onReparentByDrag: (TaskItem c, TaskItem? p) => unawaited(handleDragReparent(c, p)),
                      )
                    : Stack(
                        children: <Widget>[
                          ListView.separated(
                            key: const ValueKey<String>('tree_list_view'),
                            padding: EdgeInsets.all(tokens.space4),
                            itemCount: nodes.length,
                            separatorBuilder: (BuildContext _, int _) => SizedBox(height: tokens.space3),
                            itemBuilder: (BuildContext _, int index) => Container(
                              padding: EdgeInsets.all(tokens.space3),
                              decoration: BoxDecoration(
                                color: tokens.bgCanvas,
                                borderRadius: BorderRadius.circular(tokens.radiusMd),
                                border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: buildListRows(nodes[index], 0),
                              ),
                            ),
                          ),
                          if (_listDraggingTask != null && _listDraggingTask!.parentId != null)
                            Positioned(
                              top: tokens.space3, left: 0, right: 0,
                              child: Center(
                                child: TreeDetachRootDropZone(
                                  onDetachToRoot: (TaskItem t) => unawaited(handleDragReparent(t, null)),
                                ),
                              ),
                            ),
                        ],
                      )),
          ),
        ],
      ),
    );
  }
}
