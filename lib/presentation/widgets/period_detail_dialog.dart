import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/task_repository.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/workspace_providers.dart';
import 'linear_surface_button.dart';
import 'period_formatters.dart';
import 'task_tile.dart';
import 'task_workflow_helper.dart';

/// Fallback period detail panel shown when clicking a date in Week/Month view
/// while Day View is hidden, or clicking a month in Year view while Month View
/// is hidden.
Future<void> showPeriodDetailDialog(
  BuildContext context, {
  required Granularity granularity,
  required String periodKey,
  required DateTime anchorDate,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext _) => _PeriodDetailDialog(
      granularity: granularity,
      periodKey: periodKey,
      anchorDate: anchorDate,
    ),
  );
}

class _PeriodDetailDialog extends ConsumerStatefulWidget {
  const _PeriodDetailDialog({
    required this.granularity,
    required this.periodKey,
    required this.anchorDate,
  });

  final Granularity granularity;
  final String periodKey;
  final DateTime anchorDate;

  @override
  ConsumerState<_PeriodDetailDialog> createState() =>
      _PeriodDetailDialogState();
}

class _PeriodDetailDialogState extends ConsumerState<_PeriodDetailDialog> {
  final TextEditingController _quickController = TextEditingController();

  @override
  void dispose() {
    _quickController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final DateTime today =
        PeriodKeyUtils.dateOnly(ref.watch(localClockProvider)());
    final List<TaskItem> allTasks =
        ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];
    final Map<String, TaskItem> tasksById = ref.watch(liveTasksByIdProvider);
    final List<TaskItem> tasks = allTasks
        .where(
          (TaskItem t) =>
              t.granularity == widget.granularity &&
              t.periodKey == widget.periodKey,
        )
        .toList();
    final TaskActionsController actions = ref.read(taskActionsProvider);
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: widget.anchorDate,
      today: today,
    );

    Future<void> quickAdd() async {
      final String trimmed = _quickController.text.trim();
      if (trimmed.isEmpty) {
        return;
      }
      _quickController.clear();
      await workflow.runAction(
        () => actions.createTask(
          CreateTaskInput(
            title: trimmed,
            granularity: widget.granularity,
            periodKey: widget.periodKey,
          ),
        ),
      );
    }

    return Dialog(
      key: const ValueKey<String>('period_detail_dialog'),
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 540),
        child: Padding(
          padding: EdgeInsets.all(tokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    '${PeriodFormatters.formatPeriodBadge(widget.granularity, widget.periodKey)} · 任务明细',
                    style: AppTheme.tabular(textTheme.titleLarge!),
                  ),
                  SizedBox(width: tokens.space2),
                  Text(
                    '（对应视图已隐藏）',
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                  const Spacer(),
                  LinearSurfaceButton(
                    icon: Icons.close,
                    compact: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              SizedBox(height: tokens.space3),
              TextField(
                key: const ValueKey<String>('period_detail_quick_add'),
                controller: _quickController,
                style: textTheme.bodyMedium,
                decoration: InputDecoration(
                  hintText: '在此周期快速新增${widget.granularity.label}任务，Enter 确认',
                ),
                onSubmitted: (_) => quickAdd(),
              ),
              SizedBox(height: tokens.space3),
              Flexible(
                child: tasks.isEmpty
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(tokens.space6),
                          child: Text(
                            '该周期暂无任务',
                            style: textTheme.bodySmall?.copyWith(
                              color: tokens.textMuted,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: tasks.length,
                        itemBuilder: (BuildContext _, int index) {
                          final TaskItem task = tasks[index];
                          return TaskTile(
                            task: task,
                            parentTask: task.parentId == null
                                ? null
                                : tasksById[task.parentId!],
                            onToggleDone: () => workflow
                                .runAction(() => actions.toggleDone(task)),
                            onEdit: () => workflow.openEditDialog(task),
                            onDeferNext: () => workflow.runAction(
                              () => actions.deferTask(
                                task.id,
                                task.granularity
                                    .shiftPeriodKey(task.periodKey, 1),
                              ),
                            ),
                            onDeferPick: () => workflow.handleDeferPick(task),
                            onCopyNext: () => workflow.runAction(
                              () => actions.copyTaskToPeriod(
                                task.id,
                                task.granularity
                                    .shiftPeriodKey(task.periodKey, 1),
                              ),
                            ),
                            onCopyPick: () => workflow.handleCopyPick(task),
                            onChangeStatus: (TaskStatus s) => workflow
                                .runAction(() => actions.setStatus(task.id, s)),
                            onDelete: () => workflow.handleSafeDelete(task),
                            onUnschedule: task.isScheduled
                                ? () => workflow.runAction(
                                      () => actions.unscheduleTask(task.id),
                                      successMessage: '已取消排期',
                                    )
                                : null,
                            onOpenTree: () {
                              Navigator.of(context).pop();
                              ref
                                  .read(relationDrawerTaskIdProvider.notifier)
                                  .open(task.id);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
