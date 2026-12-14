import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../providers/workspace_providers.dart';
import '../views/tree_review/tree_filter_period.dart';
import '../views/tree_review/tree_overview_filter.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_goal_tree_graph.dart';
import 'mobile_goal_tree_graph_controls.dart';
import 'mobile_goal_tree_graph_scene.dart' show TreeDetachState;
import 'mobile_goal_tree_header.dart';
import 'mobile_goal_tree_list.dart';
import 'mobile_goal_tree_locator.dart';
import 'mobile_goal_tree_orientation.dart';
import 'mobile_goal_tree_viewport.dart';
import 'mobile_task_actions.dart' show childGranularityFor;
import 'mobile_tree_reparent_actions.dart';

export 'mobile_task_relations_dialog.dart' show showMobileTaskRelations;

class MobileGoalTree extends ConsumerStatefulWidget {
  const MobileGoalTree({super.key});

  @override
  ConsumerState<MobileGoalTree> createState() => _MobileGoalTreeState();
}

class _MobileGoalTreeState extends ConsumerState<MobileGoalTree> {
  final MobileGoalTreeViewport _viewport = MobileGoalTreeViewport();
  final GlobalKey _detachToolbarKey = GlobalKey();
  final ValueNotifier<TreeDetachState> _detachToolbarState =
      ValueNotifier<TreeDetachState>(TreeDetachState.idle);
  TaskItem? _movedTaskToFocus;

  @override
  void dispose() {
    _detachToolbarState.dispose();
    _viewport.dispose();
    super.dispose();
  }

  void _toggleCollapse(String taskId) {
    ref.read(collapsedTreeNodeIdsProvider.notifier).toggle(taskId);
    ref.read(mobileTreeFocusProvider.notifier).select(taskId);
  }

  void _expandNode(String taskId) {
    ref.read(collapsedTreeNodeIdsProvider.notifier).expand(taskId);
  }

  void _focusTask(
    String taskId, {
    List<TaskTreeNode>? forest,
    bool retainZoom = false,
  }) {
    _movedTaskToFocus = null;
    final List<String>? ancestors = ancestorIdsInForest(
      forest ?? ref.read(filteredTaskForestProvider).nodes,
      taskId,
    );
    if (ancestors == null) return;
    final CollapsedTreeNodeIdsNotifier collapseNotifier = ref.read(
      collapsedTreeNodeIdsProvider.notifier,
    );
    for (final String ancestor in ancestors) {
      collapseNotifier.expand(ancestor);
    }
    ref
        .read(mobileTreeFocusProvider.notifier)
        .select(taskId, bumpRequest: true, retainZoom: retainZoom);
  }

  void _requestMovedFocus(TaskItem task) {
    _movedTaskToFocus = task;
    _focusCommittedMove(ref.read(filteredTaskForestProvider).nodes);
  }

  void _focusCommittedMove(List<TaskTreeNode> forest) {
    final TaskItem? moved = _movedTaskToFocus;
    if (moved == null) return;
    final TaskItem? live = ref.read(liveTasksByIdProvider)[moved.id];
    if (live == null || live.parentId != moved.parentId) return;
    _focusTask(moved.id, forest: forest, retainZoom: true);
  }

  Future<void> _locateInList(List<TaskTreeNode> forest) async {
    final String? taskId = await showMobileTreeLocator(context, forest);
    if (mounted && taskId != null) _focusTask(taskId, forest: forest);
  }

  Future<void> _openCreateTask(DateTime today, {TaskItem? parent}) async {
    final DateTime anchor = parent == null
        ? today
        : (parent.granularity.tryParsePeriodRange(parent.periodKey)?.start ??
              today);
    final TaskWorkflowHelper helper = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: anchor,
      today: today,
      fullScreenEditor: true,
    );
    await helper.openCreateDialog(
      initialGranularity: parent == null
          ? Granularity.year
          : childGranularityFor(parent.granularity),
      initialParentId: parent?.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(localCalendarDayProvider);
    final TreeOverviewFilter filter = ref.watch(treeOverviewFilterProvider);
    ref.listen(treePeriodScopeProvider, (_, _) => _viewport.fit(notify: false));
    final result = ref.watch(filteredTaskForestProvider);
    final forest = result.nodes;
    final bool graphMode =
        ref.watch(treeOverviewModeProvider) == TreeOverviewMode.graph;
    final Set<String> collapsedIds = ref.watch(collapsedTreeNodeIdsProvider);
    final MobileTreeFocusState focus = ref.watch(mobileTreeFocusProvider);
    final Orientation screenOrientation = MediaQuery.orientationOf(context);
    final MobileTreeOrientationPreference preference = ref.watch(
      mobileTreeOrientationPreferenceProvider,
    );
    final summary = summarizeMobileForest(forest);
    final MobileTreeReparentActions reparent = MobileTreeReparentActions(
      TaskWorkflowHelper(
        context: context,
        ref: ref,
        anchorDate: today,
        today: today,
        fullScreenEditor: true,
      ),
      onMoved: _requestMovedFocus,
    );
    ref.listen(
      filteredTaskForestProvider,
      (_, TreeFilterResult next) => _focusCommittedMove(next.nodes),
    );
    void chooseParent(TaskItem task) => unawaited(reparent.chooseParent(task));
    void addChild(TaskItem parent) =>
        unawaited(_openCreateTask(today, parent: parent));
    void collapseAll() => ref
        .read(collapsedTreeNodeIdsProvider.notifier)
        .collapseAll(summary.parentIds);
    void expandAll() =>
        ref.read(collapsedTreeNodeIdsProvider.notifier).expandAll();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Stack(
          children: <Widget>[
            MobileGoalTreeHeader(
              filter: filter,
              graphMode: graphMode,
              nodeCount: result.matchCount ?? summary.total,
              onModeChanged: (bool value) => ref
                  .read(treeOverviewModeProvider.notifier)
                  .select(
                    value ? TreeOverviewMode.graph : TreeOverviewMode.list,
                  ),
              onCreateTask: () => unawaited(_openCreateTask(today)),
            ),
            Positioned.fill(
              child: MobileGoalTreeTopDetachBanner(
                detachToolbarKey: _detachToolbarKey,
                detachToolbarState: _detachToolbarState,
              ),
            ),
          ],
        ),
        if (filter == TreeOverviewFilter.deferred)
          const TreeFilterPeriod(mobile: true),
        Expanded(
          key: ValueKey(ref.watch(treePeriodScopeProvider)),
          child: ref
              .watch(allLiveTasksProvider)
              .when(
                data: (_) {
                  if (forest.isEmpty) {
                    return MobileGoalTreeEmptyState(
                      filtered: filter != TreeOverviewFilter.all,
                      onClear: () => ref
                          .read(treeOverviewFilterProvider.notifier)
                          .select(TreeOverviewFilter.all),
                      onCreateTask: () => unawaited(_openCreateTask(today)),
                    );
                  }
                  if (graphMode) {
                    return MobileGoalTreeGraph(
                      forest: forest,
                      collapsedIds: collapsedIds,
                      today: today,
                      viewport: _viewport,
                      orientation: preference.resolve(screenOrientation),
                      focusedTaskId: focus.taskId,
                      focusRequest: focus.requestId,
                      retainZoomForFocus: focus.retainZoom,
                      detachToolbarKey: _detachToolbarKey,
                      detachToolbarState: _detachToolbarState,
                      onToggleCollapse: _toggleCollapse,
                      onExpandNode: _expandNode,
                      onFocusTask: _focusTask,
                      onExpandAll: expandAll,
                      onCollapseAll: summary.parentIds.isEmpty
                          ? null
                          : collapseAll,
                      onChooseParent: chooseParent,
                      onAddChild: addChild,
                      onReparent: (TaskItem task, TaskItem? parent) =>
                          unawaited(reparent.move(task, parent)),
                    );
                  }
                  return MobileGoalTreeList(
                    forest: forest,
                    today: today,
                    focusedTaskId: focus.taskId,
                    collapsedIds: collapsedIds,
                    hasParents: summary.parentIds.isNotEmpty,
                    onToggleCollapse: _toggleCollapse,
                    onChooseParent: chooseParent,
                    onAddChild: addChild,
                    onLocate: () => unawaited(_locateInList(forest)),
                    onExpandAll: expandAll,
                    onCollapseAll: collapseAll,
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (Object _, StackTrace _) => Center(
                  child: TextButton(
                    onPressed: () => ref.invalidate(allLiveTasksProvider),
                    child: const Text('无法读取目标树，点此重试'),
                  ),
                ),
              ),
        ),
      ],
    );
  }
}
