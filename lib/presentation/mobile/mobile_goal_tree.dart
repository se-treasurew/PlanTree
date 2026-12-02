import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/workspace_providers.dart';
import 'mobile_task_row.dart';

class MobileGoalTree extends ConsumerWidget {
  const MobileGoalTree({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final DateTime today = ref.watch(localClockProvider)();
    final List<TaskTreeNode> forest = ref.watch(taskForestProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ColoredBox(
          color: tokens.bgSurface,
          child: Padding(
            padding: EdgeInsets.all(tokens.space4),
            child: Text('目标树总览', style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
        Expanded(
          child: ref
              .watch(allLiveTasksProvider)
              .when(
                data: (_) => ListView.builder(
                  padding: EdgeInsets.all(tokens.space3),
                  itemCount: forest.isEmpty ? 1 : forest.length,
                  itemBuilder: (BuildContext context, int index) =>
                      forest.isEmpty
                      ? const Text('创建任务后可以在这里查看上级目标和子任务。')
                      : _Branch(
                          key: ValueKey<String>(forest[index].task.id),
                          node: forest[index],
                          today: today,
                        ),
                ),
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
              _Branch(node: root, today: today)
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

class _Branch extends StatefulWidget {
  const _Branch({super.key, required this.node, required this.today});

  final TaskTreeNode node;
  final DateTime today;

  @override
  State<_Branch> createState() => _BranchState();
}

class _BranchState extends State<_Branch> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TaskTreeNode node = widget.node;
    final TaskItem task = node.task;
    final DateTime anchor =
        task.granularity.tryParsePeriodRange(task.periodKey)?.start ??
        widget.today;
    final Widget row = MobileTaskRow(
      task: task,
      anchorDate: anchor,
      today: widget.today,
      viewHidden: node.isViewHidden,
      showPeriod: true,
    );
    if (node.isLeaf) return row;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              tooltip: _expanded ? '折叠子任务' : '展开子任务',
              color: tokens.textSecondary,
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(_expanded ? Icons.expand_more : Icons.chevron_right),
            ),
            Expanded(child: row),
          ],
        ),
        if (_expanded)
          Padding(
            padding: EdgeInsets.only(left: tokens.space3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final TaskTreeNode child in node.children)
                  _Branch(
                    key: ValueKey<String>(child.task.id),
                    node: child,
                    today: widget.today,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
