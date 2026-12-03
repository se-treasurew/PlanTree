import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/workspace_providers.dart';
import '../views/tree_review/tree_overview_filter.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_goal_tree_branch.dart';
import 'mobile_goal_tree_graph.dart';
import 'mobile_goal_tree_header.dart';
import 'mobile_goal_tree_orientation.dart';
import 'mobile_goal_tree_viewport.dart';
import 'mobile_tree_reparent_actions.dart';

export 'mobile_task_relations_dialog.dart' show showMobileTaskRelations;

final _mobileFilteredForestProvider = Provider.autoDispose<List<TaskTreeNode>>(
  (Ref ref) => applyTreeOverviewFilter(
    ref.watch(taskForestProvider),
    ref.watch(treeOverviewFilterProvider),
  ),
);

class MobileGoalTree extends ConsumerStatefulWidget {
  const MobileGoalTree({super.key});

  @override
  ConsumerState<MobileGoalTree> createState() => _MobileGoalTreeState();
}

class _MobileGoalTreeState extends ConsumerState<MobileGoalTree> {
  final MobileGoalTreeViewport _viewport = MobileGoalTreeViewport();
  bool _graphMode = true;
  Set<String> _collapsedIds = const <String>{};
  String? _focusedTaskId;
  int _focusRequest = 0;
  bool _retainZoomForFocus = false;
  TaskItem? _movedTaskToFocus;

  @override
  void dispose() {
    _viewport.dispose();
    super.dispose();
  }

  void _toggleCollapse(String taskId) {
    setState(() {
      final Set<String> next = <String>{..._collapsedIds};
      if (!next.add(taskId)) next.remove(taskId);
      _collapsedIds = next;
      _focusedTaskId = taskId;
    });
  }

  void _focusTask(
    String taskId, {
    List<TaskTreeNode>? forest,
    bool retainZoom = false,
  }) {
    _movedTaskToFocus = null;
    final Map<String, String?> parents = <String, String?>{};
    void collect(TaskTreeNode node, String? parentId) {
      final String id = node.task.id;
      parents[id] = parentId;
      for (final TaskTreeNode child in node.children) {
        collect(child, id);
      }
    }

    for (final TaskTreeNode root
        in forest ?? ref.read(_mobileFilteredForestProvider)) {
      collect(root, null);
    }
    if (!parents.containsKey(taskId)) return;
    final Set<String> next = <String>{..._collapsedIds};
    String? ancestor = parents[taskId];
    while (ancestor != null) {
      next.remove(ancestor);
      ancestor = parents[ancestor];
    }
    setState(() {
      if (next.length != _collapsedIds.length) _collapsedIds = next;
      _focusedTaskId = taskId;
      _retainZoomForFocus = retainZoom;
      _focusRequest++;
    });
  }

  void _requestMovedFocus(TaskItem task) {
    _movedTaskToFocus = task;
    _focusCommittedMove(ref.read(_mobileFilteredForestProvider));
  }

  void _focusCommittedMove(List<TaskTreeNode> forest) {
    final TaskItem? moved = _movedTaskToFocus;
    if (moved == null) return;
    final TaskItem? live = ref.read(liveTasksByIdProvider)[moved.id];
    if (live == null || live.parentId != moved.parentId) return;
    _focusTask(moved.id, forest: forest, retainZoom: true);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final DateTime today = ref.watch(localClockProvider)();
    final TreeOverviewFilter filter = ref.watch(treeOverviewFilterProvider);
    final List<TaskTreeNode> forest = ref.watch(_mobileFilteredForestProvider);
    final Orientation screenOrientation = MediaQuery.orientationOf(context);
    final MobileTreeOrientationPreference preference = ref.watch(
      mobileTreeOrientationPreferenceProvider,
    );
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
      _mobileFilteredForestProvider,
      (_, forest) => _focusCommittedMove(forest),
    );
    void chooseParent(TaskItem task) => unawaited(reparent.chooseParent(task));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MobileGoalTreeHeader(
          filter: filter,
          graphMode: _graphMode,
          onModeChanged: (bool value) => setState(() => _graphMode = value),
        ),
        Expanded(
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
                    );
                  }
                  if (_graphMode) {
                    return MobileGoalTreeGraph(
                      forest: forest,
                      collapsedIds: _collapsedIds,
                      today: today,
                      viewport: _viewport,
                      orientation: preference.resolve(screenOrientation),
                      landscape: screenOrientation == Orientation.landscape,
                      focusedTaskId: _focusedTaskId,
                      focusRequest: _focusRequest,
                      retainZoomForFocus: _retainZoomForFocus,
                      onToggleCollapse: _toggleCollapse,
                      onFocusTask: _focusTask,
                      onExpandAll: () =>
                          setState(() => _collapsedIds = const <String>{}),
                      onChooseParent: chooseParent,
                      onReparent: (TaskItem task, TaskItem? parent) =>
                          unawaited(reparent.move(task, parent)),
                    );
                  }
                  return ListView.separated(
                    key: const ValueKey<String>('mobile_tree_list'),
                    padding: EdgeInsets.all(tokens.space3),
                    itemCount: forest.length,
                    separatorBuilder: (BuildContext _, int _) =>
                        SizedBox(height: tokens.space3),
                    itemBuilder: (BuildContext context, int index) =>
                        MobileGoalTreeBranch(
                          key: ValueKey<String>(forest[index].task.id),
                          node: forest[index],
                          today: today,
                          initiallyExpanded: true,
                          collapsedNodeIds: _collapsedIds,
                          onToggleCollapse: _toggleCollapse,
                          onChooseParent: chooseParent,
                        ),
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
