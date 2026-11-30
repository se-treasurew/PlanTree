import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import 'linear_surface_button.dart';
import 'period_formatters.dart';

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
}

/// Granularity selector (Create) or immutable badge (Edit) inside task editor.
class TaskGranularityField extends StatelessWidget {
  const TaskGranularityField({
    super.key,
    required this.isEditing,
    required this.granularity,
    required this.onSelect,
  });

  final bool isEditing;
  final Granularity granularity;
  final ValueChanged<Granularity> onSelect;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        Text('粒度', style: textTheme.bodySmall),
        SizedBox(width: tokens.space3),
        if (isEditing)
          Container(
            padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 3),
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
          )
        else
          Wrap(
            spacing: tokens.space1,
            children: Granularity.values.map((Granularity g) {
              return LinearSurfaceButton(
                key: ValueKey<String>('editor_gran_${g.name}'),
                label: g.label,
                compact: true,
                isActive: granularity == g,
                onTap: () => onSelect(g),
              );
            }).toList(),
          ),
      ],
    );
  }
}

/// Parent task picker filtered strictly to `parent.granularity > child`.
class TaskParentDropdown extends StatelessWidget {
  const TaskParentDropdown({
    super.key,
    required this.value,
    required this.candidates,
    required this.onChanged,
  });

  final String? value;
  final List<TaskItem> candidates;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        Text('父任务', style: textTheme.bodySmall),
        SizedBox(width: tokens.space2),
        Expanded(
          child: DropdownButtonHideUnderline(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: tokens.space2),
              decoration: BoxDecoration(
                color: tokens.bgSurface,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                border: Border.all(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
              child: DropdownButton<String?>(
                key: const ValueKey<String>('editor_parent_dropdown'),
                isExpanded: true,
                isDense: true,
                value: value,
                dropdownColor: tokens.bgSurface,
                elevation: 0,
                style: AppTheme.tabular(
                  textTheme.bodySmall!.copyWith(color: tokens.textPrimary),
                ),
                items: <DropdownMenuItem<String?>>[
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('无父任务（独立节点）'),
                  ),
                  ...candidates.map(
                    (TaskItem parent) => DropdownMenuItem<String?>(
                      value: parent.id,
                      child: Text(
                        '[${PeriodFormatters.formatPeriodBadge(parent.granularity, parent.periodKey)}] ${parent.title}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
