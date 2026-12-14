import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';

class TaskScheduleReminderField extends StatelessWidget {
  const TaskScheduleReminderField({
    super.key,
    required this.offset,
    required this.onChanged,
    required this.touchTarget,
  });

  static const List<int> _presetOffsets = <int>[0, 5, 10, 15, 30, 60];

  final int? offset;
  final ValueChanged<int?> onChanged;
  final bool touchTarget;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final choices = <int>{..._presetOffsets, ?offset}.toList()..sort();
    final label = Text('提醒提前量', style: textTheme.bodySmall);
    final picker = DropdownButtonHideUnderline(
      child: Container(
        constraints: touchTarget
            ? BoxConstraints(minHeight: tokens.touchTargetMin)
            : null,
        padding: EdgeInsets.symmetric(horizontal: tokens.space2),
        decoration: BoxDecoration(
          color: tokens.bgSurface,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: DropdownButton<int?>(
          isExpanded: true,
          isDense: !touchTarget,
          key: const ValueKey('editor_reminder_picker'),
          value: offset,
          dropdownColor: tokens.bgSurface,
          elevation: 0,
          style: AppTheme.tabular(textTheme.bodySmall!),
          items: <DropdownMenuItem<int?>>[
            const DropdownMenuItem<int?>(value: null, child: Text('不提醒')),
            for (final int offset in choices)
              DropdownMenuItem<int?>(
                value: offset,
                child: Text(
                  offset == 0 ? '准点提醒' : '提前 $offset 分钟',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final em = MediaQuery.textScalerOf(context).scale(12);
        if (touchTarget && bounds.maxWidth < em * 13 + tokens.touchTargetMin) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              label,
              SizedBox(height: tokens.space1),
              picker,
            ],
          );
        }
        return Row(
          children: [
            label,
            SizedBox(width: tokens.space3),
            Expanded(child: picker),
          ],
        );
      },
    );
  }
}
