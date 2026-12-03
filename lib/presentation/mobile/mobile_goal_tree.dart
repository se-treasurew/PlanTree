import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/workspace_providers.dart';
import '../views/tree_review/tree_overview_filter.dart';
import 'mobile_goal_tree_branch.dart';
import 'mobile_goal_tree_graph.dart';
import 'mobile_goal_tree_header.dart';

class MobileGoalTree extends ConsumerStatefulWidget {
  const MobileGoalTree({super.key});

  @override
  ConsumerState<MobileGoalTree> createState() => _MobileGoalTreeState();
}

class _MobileGoalTreeState extends ConsumerState<MobileGoalTree> {
  bool _graphMode = true;
  bool _initialized = false;
  Set<String> _collapsedIds = <String>{};

  void _initializeCollapse(List<TaskTreeNode> forest) {
    if (_initialized || forest.isEmpty) return;
    _collapsedIds = const TreeGraphLayoutService().collectExpandableIds(forest);
    _collapsedIds.removeAll(forest.map((TaskTreeNode root) => root.task.id));
    _initialized = true;
  }

  void _toggleCollapse(String taskId) {
    setState(() {
      if (!_collapsedIds.add(taskId)) _collapsedIds.remove(taskId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final DateTime today = ref.watch(localClockProvider)();
    final TreeOverviewFilter filter = ref.watch(treeOverviewFilterProvider);
    final List<TaskTreeNode> forest = applyTreeOverviewFilter(
      ref.watch(taskForestProvider),
      filter,
    );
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
                    return _EmptyState(
                      filtered: filter != TreeOverviewFilter.all,
                      onClear: () => ref
                          .read(treeOverviewFilterProvider.notifier)
                          .select(TreeOverviewFilter.all),
                    );
                  }
                  _initializeCollapse(forest);
                  if (_graphMode) {
                    return MobileGoalTreeGraph(
                      forest: forest,
                      collapsedIds: _collapsedIds,
                      today: today,
                      onToggleCollapse: _toggleCollapse,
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

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.filtered, required this.onClear});

  final bool filtered;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(tokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              filtered ? '暂无符合条件的任务节点' : '创建任务后可以在这里查看上级目标和子任务。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.textSecondary),
            ),
            if (filtered)
              TextButton(
                key: const ValueKey<String>('mobile_tree_filter_clear'),
                onPressed: onClear,
                child: const Text('清除筛选'),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showMobileTaskRelations(
  BuildContext context,
  TaskItem task,
  DateTime today,
) => showDialog<void>(
  context: context,
  builder: (_) => _RelationDialog(focusId: task.id, today: today),
);

class _RelationDialog extends ConsumerWidget {
  const _RelationDialog({required this.focusId, required this.today});

  final String focusId;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TaskTreeNode? root = _findRoot(ref);
    return Dialog(
      insetPadding: EdgeInsets.all(tokens.space3),
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.all(tokens.space3),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '关联复盘树',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  color: tokens.textSecondary,
                  tooltip: '关闭关联复盘树',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (root != null)
              MobileGoalTreeBranch(
                node: root,
                today: today,
                initiallyExpanded: true,
                expandDescendants: true,
              )
            else
              const Text('任务已不存在。'),
          ],
        ),
      ),
    );
  }

  TaskTreeNode? _findRoot(WidgetRef ref) {
    try {
      return ref
          .watch(taskRelationServiceProvider)
          .buildRelationTree(
            focusTaskId: focusId,
            liveTasks:
                ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[],
            settings:
                ref.watch(appSettingsStreamProvider).value ??
                AppSettings.defaults,
          )
          .rootNode;
    } on TaskNotFoundException {
      return null;
    }
  }
}
