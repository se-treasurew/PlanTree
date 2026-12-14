import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_color.dart';
import 'task_color_mark.dart';

class TaskEditorColorField extends StatelessWidget {
  const TaskEditorColorField({
    super.key,
    required this.color,
    required this.touchTarget,
    required this.onChanged,
    this.label = '任务色标',
    this.unavailableReason,
  });

  final TaskColor? color;
  final String label;
  final bool touchTarget;
  final ValueChanged<TaskColor?> onChanged;
  final String? unavailableReason;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String? reason = unavailableReason;
    final DropdownButton<String> picker = DropdownButton<String>(
      key: const ValueKey<String>('editor_color_picker'),
      value: color?.key ?? '',
      isExpanded: true,
      isDense: !touchTarget,
      dropdownColor: tokens.bgSurface,
      elevation: 0,
      style: textTheme.bodySmall,
      items: <DropdownMenuItem<String>>[
        for (final TaskColor? option in <TaskColor?>[null, ...TaskColor.values])
          DropdownMenuItem<String>(
            key: ValueKey<String>('editor_color_${option?.key ?? 'none'}'),
            value: option?.key ?? '',
            child: TaskColorTitle(
              color: option,
              labeled: false,
              child: Text(taskColorName(option)),
            ),
          ),
      ],
      onChanged: reason != null
          ? null
          : (String? key) => onChanged(TaskColor.tryParse(key)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(label, style: textTheme.bodySmall),
            SizedBox(width: tokens.space2),
            Expanded(
              child: Container(
                constraints: BoxConstraints(
                  minHeight: touchTarget ? tokens.touchTargetMin : 34,
                ),
                padding: EdgeInsets.symmetric(horizontal: tokens.space2),
                decoration: BoxDecoration(
                  color: tokens.bgSurface,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(
                    color: tokens.borderSubtle,
                    width: tokens.borderWidth,
                  ),
                ),
                child: Center(
                  child: DropdownButtonHideUnderline(child: picker),
                ),
              ),
            ),
          ],
        ),
        if (reason != null)
          Padding(
            padding: EdgeInsets.only(top: tokens.space1),
            child: Text(
              reason,
              style: textTheme.labelSmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}
