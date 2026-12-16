import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/parent_candidate.dart';
import '../../domain/models/task_color.dart';
import 'linear_surface_button.dart';
import 'parent_picker_option_row.dart';
import 'period_formatters.dart';
import 'period_range_tooltip.dart';

/// Output value returned by [showTaskEditorDialog] when the user saves.
class TaskEditorResult {
  const TaskEditorResult({
    required this.title,
    required this.note,
    required this.granularity,
    required this.periodKey,
    required this.parentId,
    required this.startMinute,
    required this.endMinute,
    required this.remindOffsetMinutes,
    required this.clearedSchedule,
    this.color,
  });

  final String title;
  final String? note;
  final Granularity granularity;
  final String periodKey;
  final String? parentId;
  final int? startMinute;
  final int? endMinute;
  final int? remindOffsetMinutes;
  final bool clearedSchedule;
  final TaskColor? color;
}

/// Granularity selector (Create) or immutable badge (Edit) inside task editor.
class TaskGranularityField extends StatelessWidget {
  const TaskGranularityField({
    super.key,
    required this.isEditing,
    required this.granularity,
    required this.onSelect,
    this.touchTarget = false,
  });

  final bool isEditing;
  final Granularity granularity;
  final ValueChanged<Granularity> onSelect;
  final bool touchTarget;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        Text('粒度', style: textTheme.bodySmall),
        SizedBox(width: tokens.space3),
        if (isEditing)
          Flexible(
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space2,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: tokens.bgCanvas,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                border: Border.all(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
              child: Text(
                '${granularity.label}任务（创建后不可修改）',
                style: textTheme.labelSmall,
              ),
            ),
          )
        else
          Flexible(
            child: Wrap(
              spacing: tokens.space1,
              runSpacing: tokens.space1,
              children: Granularity.values.map((Granularity g) {
                return LinearSurfaceButton(
                  key: ValueKey<String>('editor_gran_${g.name}'),
                  label: g.label,
                  compact: true,
                  isActive: granularity == g,
                  touchTarget: touchTarget,
                  onTap: () => onSelect(g),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}

/// Crisp Light parent selector trigger inside [showTaskEditorDialog] that
/// opens the unified current-period-first parent picker dialog.
class TaskParentSelectorField extends StatefulWidget {
  const TaskParentSelectorField({
    super.key,
    required this.selectedEntry,
    this.linkedToGoal = false,
    required this.recommendedCount,
    required this.totalCandidateCount,
    required this.onPick,
    this.onClear,
    this.touchTarget = false,
  });

  final ParentCandidateEntry? selectedEntry;
  final bool linkedToGoal;
  final int recommendedCount;
  final int totalCandidateCount;
  final VoidCallback onPick;
  final VoidCallback? onClear;
  final bool touchTarget;

  @override
  State<TaskParentSelectorField> createState() =>
      _TaskParentSelectorFieldState();
}

class _TaskParentSelectorFieldState extends State<TaskParentSelectorField> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ParentCandidateEntry? selected = widget.selectedEntry;

    final String emptyHint = widget.linkedToGoal
        ? '直属长期目标（可在目标树中调整）'
        : widget.recommendedCount > 0
        ? '无父任务（当前周期 ${widget.recommendedCount} 项可选）'
        : (widget.totalCandidateCount > 0
              ? '无父任务（其他周期 ${widget.totalCandidateCount} 项可选）'
              : '无父任务（独立节点）');

    return Row(
      children: <Widget>[
        Text('父任务', style: textTheme.bodySmall),
        SizedBox(width: tokens.space2),
        Expanded(
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              key: const ValueKey<String>('editor_parent_dropdown'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onPick,
              child: AnimatedContainer(
                duration: tokens.hoverDuration,
                height: widget.touchTarget ? 48 : 34,
                padding: EdgeInsets.symmetric(horizontal: tokens.space2),
                decoration: BoxDecoration(
                  color: _hovered ? tokens.bgHover : tokens.bgSurface,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(
                    color: _hovered ? tokens.borderStrong : tokens.borderSubtle,
                    width: tokens.borderWidth,
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: selected == null
                          ? Text(
                              emptyHint,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.tabular(
                                (textTheme.bodySmall ?? const TextStyle())
                                    .copyWith(color: tokens.textMuted),
                              ),
                            )
                          : PeriodRangeTooltip(
                              granularity: selected.task.granularity,
                              periodKey: selected.task.periodKey,
                              child: Text(
                                '[${PeriodFormatters.formatPeriodBadge(selected.task.granularity, selected.task.periodKey)}] ${selected.task.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.tabular(
                                  (textTheme.bodySmall ?? const TextStyle())
                                      .copyWith(color: tokens.textPrimary),
                                ),
                              ),
                            ),
                    ),
                    if (selected != null &&
                        (selected.isCrossPeriod ||
                            selected.isFinished)) ...<Widget>[
                      SizedBox(width: tokens.space1),
                      ParentCandidateMetaPills(entry: selected),
                    ],
                    if (!widget.touchTarget &&
                        selected != null &&
                        widget.onClear != null) ...<Widget>[
                      SizedBox(width: tokens.space1),
                      GestureDetector(
                        key: const ValueKey<String>('editor_parent_clear'),
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onClear,
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: tokens.textMuted,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(width: tokens.space1),
                    Icon(
                      Icons.unfold_more_rounded,
                      size: 15,
                      color: tokens.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.touchTarget && selected != null && widget.onClear != null)
          IconButton(
            key: const ValueKey<String>('editor_parent_clear'),
            tooltip: '解除关联',
            color: tokens.textSecondary,
            icon: const Icon(Icons.close_rounded),
            onPressed: widget.onClear,
          ),
      ],
    );
  }
}
