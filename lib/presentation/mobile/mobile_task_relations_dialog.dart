import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import 'mobile_goal_tree_branch.dart';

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
