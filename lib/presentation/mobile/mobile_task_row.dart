import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/task_text_content.dart';
import '../widgets/task_tile_parts.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_task_actions.dart';

/// Compact touch task card with the shared status and metadata presentation.
class MobileTaskRow extends ConsumerWidget {
  const MobileTaskRow({
    super.key,
    required this.task,
    required this.anchorDate,
    required this.today,
    this.showPeriod = false,
    this.viewHidden = false,
    this.onOpenRelations,
    this.onSchedule,
    this.onUnschedule,
  });

  final TaskItem task;
  final DateTime anchorDate;
  final DateTime today;
  final bool showPeriod;
  final bool viewHidden;
  final VoidCallback? onOpenRelations;
  final ValueChanged<TaskItem>? onSchedule;
  final ValueChanged<TaskItem>? onUnschedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TaskItem? parent = ref.watch(liveTasksByIdProvider)[task.parentId];
    final bool overdue = ref
        .watch(taskLifecycleServiceProvider)
        .isOverdue(task, today);
    final bool hasNote = task.note?.trim().isNotEmpty ?? false;
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: anchorDate,
      today: today,
      fullScreenEditor: true,
    );
    void showActions() => showMobileTaskActions(
      context: context,
      task: task,
      workflow: workflow,
      onOpenRelations: onOpenRelations,
      onAddChild: () => workflow.openCreateDialog(
        initialGranularity: childGranularityFor(task.granularity),
        initialParentId: task.id,
      ),
      onSchedule: onSchedule,
      onUnschedule: onUnschedule,
    );

    final String toggleLabel = task.isCancelled
        ? '已取消'
        : (task.isDone ? '恢复待办' : '完成任务');
    final VoidCallback? toggle = task.isCancelled
        ? null
        : () => workflow.toggleDone(task);
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.space1),
      child: Material(
        color: tokens.bgSurface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: tokens.touchTargetMin,
              height: tokens.touchTargetMin,
              child: Semantics(
                enabled: toggle != null,
                checked: task.isDone,
                label: '$toggleLabel，${task.title}',
                onTap: toggle,
                excludeSemantics: true,
                child: Tooltip(
                  message: toggleLabel,
                  child: GestureDetector(
                    key: ValueKey<String>('mobile_task_status_${task.id}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: toggle,
                    child: Center(
                      child: TaskStatusCheckbox(status: task.status),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                button: true,
                hint: '编辑任务，也可长按打开任务操作',
                child: InkWell(
                  key: ValueKey<String>('mobile_task_edit_${task.id}'),
                  onTap: () => workflow.openEditDialog(task),
                  onLongPress: showActions,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  child: Container(
                    constraints: BoxConstraints(
                      minHeight: tokens.touchTargetMin,
                    ),
                    padding: EdgeInsets.symmetric(
                      vertical: hasNote ? tokens.space2 : tokens.space1,
                    ),
                    child: TaskTextContent(
                      task: task,
                      parentTask: parent,
                      isOverdue: overdue,
                      viewHidden: viewHidden,
                      titleMaxLines: 2,
                      touchLayout: true,
                      showPeriod: showPeriod,
                      showReminder: true,
                      showOverdueBadge: true,
                    ),
                  ),
                ),
              ),
            ),
            if (task.isTodo && task.granularity != Granularity.day)
              LinearSurfaceButton(
                key: ValueKey('goal_defer_${task.id}'),
                label: '顺延',
                tooltip: '选择顺延目标周期',
                touchTarget: true,
                compact: true,
                onTap: () => workflow.handleDeferPick(task),
              ),
            SizedBox(
              width: tokens.touchTargetMin,
              height: tokens.touchTargetMin,
              child: IconButton(
                key: ValueKey<String>('mobile_task_menu_${task.id}'),
                tooltip: '更多任务操作',
                color: tokens.textSecondary,
                onPressed: showActions,
                icon: const Icon(Icons.more_horiz),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
