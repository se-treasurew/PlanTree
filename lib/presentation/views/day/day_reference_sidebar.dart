import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../providers/day_view_providers.dart';
import '../../widgets/task_context_menu.dart';
import 'upper_reference_section_header.dart';
import 'upper_task_drop_row.dart';

/// Collapsible 240px left reference sidebar for Day View.
///
/// Shows enabled upper-level Week / Month / Year tasks for the selected date,
/// allows collapsing each granularity independently, and accepts dragged Day
/// tasks to establish `parent_id` attribution links.
class DayReferenceSidebar extends StatelessWidget {
  const DayReferenceSidebar({
    super.key,
    required this.sections,
    required this.onCreateUpperTask,
    required this.onEditUpperTask,
    required this.onToggleDone,
    required this.onDeleteUpperTask,
    required this.onAttachChild,
    this.width = sidebarWidth,
    this.showRightBorder = true,
    this.today,
    this.collapsedGranularities = const <Granularity>{},
    this.onToggleSection,
    this.onExpandSection,
    this.onOpenTree,
    this.onDeferNext,
    this.onDeferPick,
    this.onCopyNext,
    this.onCopyPick,
    this.onChangeStatus,
  });

  static const double sidebarWidth = 240.0;

  final List<UpperReferenceSection> sections;
  final double width;
  final bool showRightBorder;
  final DateTime? today;
  final Set<Granularity> collapsedGranularities;
  final ValueChanged<Granularity>? onToggleSection;
  final ValueChanged<Granularity>? onExpandSection;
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
      width: width,
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        border: showRightBorder
            ? Border(
                right: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              )
            : null,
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
                for (final UpperReferenceSection section in sections)
                  ..._buildSection(tokens, textTheme, section),
              ],
            ),
    );
  }

  List<Widget> _buildSection(
    AppTokens tokens,
    TextTheme textTheme,
    UpperReferenceSection section,
  ) {
    final bool isCollapsed =
        collapsedGranularities.contains(section.granularity);
    final bool isCurrentPeriod = today == null ||
        section.periodKey ==
            section.granularity.periodKeyForDate(PeriodKeyUtils.dateOnly(today!));
    return <Widget>[
      UpperReferenceSectionHeader(
        section: section,
        isCollapsed: isCollapsed,
        isCurrentPeriod: isCurrentPeriod,
        onToggle: onToggleSection == null
            ? null
            : () => onToggleSection!(section.granularity),
        onExpandForDrag: onExpandSection == null
            ? null
            : () => onExpandSection!(section.granularity),
        onAdd: () {
          onExpandSection?.call(section.granularity);
          onCreateUpperTask(section.granularity, section.periodKey);
        },
      ),
      if (isCollapsed)
        SizedBox(height: tokens.space2)
      else ...<Widget>[
        SizedBox(height: tokens.space1),
        if (section.tasks.isEmpty)
          Padding(
            padding: EdgeInsets.only(
              left: tokens.space2,
              bottom: tokens.space3,
            ),
            child: Text(
              '暂无${section.granularity.label}任务',
              style: textTheme.labelSmall?.copyWith(color: tokens.textMuted),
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
                onAttachChild: (TaskItem child) => onAttachChild(child, task),
                onOpenTree: onOpenTree == null ? null : () => onOpenTree!(task),
                menuCallbacks: TaskContextMenuCallbacks(
                  onToggleDone: () => onToggleDone(task),
                  onEdit: () => onEditUpperTask(task),
                  onOpenTree:
                      onOpenTree == null ? null : () => onOpenTree!(task),
                  onDeferNext:
                      onDeferNext == null ? null : () => onDeferNext!(task),
                  onDeferPick:
                      onDeferPick == null ? null : () => onDeferPick!(task),
                  onCopyNext:
                      onCopyNext == null ? null : () => onCopyNext!(task),
                  onCopyPick:
                      onCopyPick == null ? null : () => onCopyPick!(task),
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
    ];
  }
}
