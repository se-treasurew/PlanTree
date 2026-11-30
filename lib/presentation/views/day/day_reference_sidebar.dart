import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../providers/day_view_providers.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/task_context_menu.dart';
import 'upper_task_drop_row.dart';

/// Collapsible 240px left reference sidebar for Day View.
///
/// Shows enabled upper-level Week / Month / Year tasks for the selected date
/// and accepts dragged Day tasks to establish `parent_id` attribution links.
class DayReferenceSidebar extends StatelessWidget {
  const DayReferenceSidebar({
    super.key,
    required this.sections,
    required this.onCreateUpperTask,
    required this.onEditUpperTask,
    required this.onToggleDone,
    required this.onDeleteUpperTask,
    required this.onAttachChild,
    this.onOpenTree,
    this.onDeferNext,
    this.onDeferPick,
    this.onCopyNext,
    this.onCopyPick,
    this.onChangeStatus,
  });

  static const double sidebarWidth = 240.0;

  final List<UpperReferenceSection> sections;
  final void Function(Granularity granularity, String periodKey)
      onCreateUpperTask;
  final ValueChanged<TaskItem> onEditUpperTask;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem> onDeleteUpperTask;
  final void Function(TaskItem childTask, TaskItem parentTask) onAttachChild;
  final ValueChanged<TaskItem>? onOpenTree;
  final ValueChanged<TaskItem>? onDeferNext;
  final ValueChanged<TaskItem>? onDeferPick;
  final ValueChanged<TaskItem>? onCopyNext;
  final ValueChanged<TaskItem>? onCopyPick;
  final void Function(TaskItem task, TaskStatus status)? onChangeStatus;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      key: const ValueKey<String>('day_reference_sidebar'),
      width: sidebarWidth,
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        border: Border(
          right: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: sections.isEmpty
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(tokens.space4),
                child: Text(
                  '上层周/月/年视图均已隐藏',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                ),
              ),
            )
          : ListView(
              padding: EdgeInsets.all(tokens.space3),
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.only(bottom: tokens.space3),
                  child: Text(
                    '上层参考 · 拖拽日任务至此关联',
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ),
                for (final UpperReferenceSection section in sections) ...<Widget>[
                  _UpperSectionHeader(
                    section: section,
                    onAdd: () => onCreateUpperTask(
                      section.granularity,
                      section.periodKey,
                    ),
                  ),
                  SizedBox(height: tokens.space1),
                  if (section.tasks.isEmpty)
                    Padding(
                      padding: EdgeInsets.only(
                        left: tokens.space2,
                        bottom: tokens.space3,
                      ),
                      child: Text(
                        '暂无${section.granularity.label}任务',
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    )
                  else ...<Widget>[
                    for (final TaskItem task in section.tasks)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: UpperTaskDropRow(
                          task: task,
                          onTap: () => onEditUpperTask(task),
                          onToggleDone: () => onToggleDone(task),
                          onDelete: () => onDeleteUpperTask(task),
                          onAttachChild: (TaskItem child) =>
                              onAttachChild(child, task),
                          onOpenTree: onOpenTree == null
                              ? null
                              : () => onOpenTree!(task),
                          menuCallbacks: TaskContextMenuCallbacks(
                            onToggleDone: () => onToggleDone(task),
                            onEdit: () => onEditUpperTask(task),
                            onOpenTree: onOpenTree == null
                                ? null
                                : () => onOpenTree!(task),
                            onDeferNext: onDeferNext == null
                                ? null
                                : () => onDeferNext!(task),
                            onDeferPick: onDeferPick == null
                                ? null
                                : () => onDeferPick!(task),
                            onCopyNext: onCopyNext == null
                                ? null
                                : () => onCopyNext!(task),
                            onCopyPick: onCopyPick == null
                                ? null
                                : () => onCopyPick!(task),
                            onChangeStatus: onChangeStatus == null
                                ? null
                                : (TaskStatus s) => onChangeStatus!(task, s),
                            onDelete: () => onDeleteUpperTask(task),
                          ),
                        ),
                      ),
                    SizedBox(height: tokens.space3),
                  ],
                ],
              ],
            ),
    );
  }
}

class _UpperSectionHeader extends StatelessWidget {
  const _UpperSectionHeader({
    required this.section,
    required this.onAdd,
  });

  final UpperReferenceSection section;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            PeriodFormatters.formatGranularitySectionTitle(
              section.granularity,
              section.periodKey,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.tabular(textTheme.titleSmall!),
          ),
        ),
        LinearSurfaceButton(
          key: ValueKey<String>('add_upper_${section.granularity.name}'),
          icon: Icons.add,
          compact: true,
          tooltip: '新建${section.granularity.label}任务',
          onTap: onAdd,
        ),
      ],
    );
  }
}
