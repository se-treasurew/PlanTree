import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../providers/workspace_providers.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_goal_tree_branch.dart';
import 'mobile_goal_tree_orientation.dart';
import 'mobile_tree_reparent_actions.dart';

Future<void> showMobileTaskRelations(
  BuildContext context,
  TaskItem task,
  DateTime today,
) {
  final AppTokens tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: tokens.bgSurface,
    elevation: 0,
    isScrollControlled: true,
    useSafeArea: true,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.radiusLg),
      ),
      side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.82,
      child: SafeArea(
        top: false,
        child: _RelationSheet(focusId: task.id, today: today),
      ),
    ),
  );
}

class _RelationSheet extends ConsumerWidget {
  const _RelationSheet({required this.focusId, required this.today});

  final String focusId;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TaskTreeNode? root = _findRoot(ref);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: today,
      today: today,
      fullScreenEditor: true,
    );
    final MobileTreeReparentActions reparent = MobileTreeReparentActions(
      workflow,
      onMoved: (_) {},
    );

    Future<void> addChild(TaskItem parent) async {
      final Granularity childGranularity = switch (parent.granularity) {
        Granularity.year => Granularity.month,
        Granularity.month => Granularity.week,
        Granularity.week || Granularity.day => Granularity.day,
      };
      await workflow.openCreateDialog(
        initialGranularity: childGranularity,
        initialParentId: parent.id,
      );
    }

    void openInGoalTree() {
      Navigator.of(context).pop();
      ref
          .read(treeOverviewModeProvider.notifier)
          .select(TreeOverviewMode.graph);
      ref
          .read(mobileTreeFocusProvider.notifier)
          .select(focusId, bumpRequest: true);
      ref.read(shellNavigationProvider.notifier).select(AppSection.treeReview);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: Container(
            width: 32,
            height: 4,
            margin: EdgeInsets.only(top: tokens.space2),
            decoration: BoxDecoration(
              color: tokens.borderStrong,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.space4,
            tokens.space2,
            tokens.space2,
            tokens.space2,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '关联复盘树',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (root != null) ...<Widget>[
                LinearSurfaceButton(
                  key: const ValueKey<String>('mobile_relations_open_tree'),
                  icon: Icons.open_in_full,
                  tooltip: '在目标树中查看',
                  compact: true,
                  touchTarget: true,
                  onTap: openInGoalTree,
                ),
                SizedBox(width: tokens.space1),
              ],
              LinearSurfaceButton(
                icon: Icons.close,
                tooltip: '关闭关联复盘树',
                compact: true,
                touchTarget: true,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Divider(
          height: tokens.borderWidth,
          thickness: tokens.borderWidth,
          color: tokens.borderSubtle,
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.all(tokens.space3),
            children: <Widget>[
              if (root != null)
                MobileGoalTreeBranch(
                  node: root,
                  today: today,
                  initiallyExpanded: true,
                  expandDescendants: true,
                  focusedTaskId: focusId,
                  onChooseParent: (TaskItem task) =>
                      unawaited(reparent.chooseParent(task)),
                  onAddChild: (TaskItem task) => unawaited(addChild(task)),
                )
              else
                Padding(
                  padding: EdgeInsets.all(tokens.space4),
                  child: Text(
                    '任务已不存在。',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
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
