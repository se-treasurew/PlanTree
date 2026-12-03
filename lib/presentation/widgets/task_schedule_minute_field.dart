import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import 'linear_surface_button.dart';

class TaskScheduleMinuteField extends StatelessWidget {
  const TaskScheduleMinuteField({
    super.key,
    required this.label,
    required this.minute,
    required this.minMinute,
    required this.maxMinute,
    required this.onPick,
    required this.touchTarget,
  });

  final String label;
  final int minute;
  final int minMinute;
  final int maxMinute;
  final ValueChanged<int> onPick;
  final bool touchTarget;

  static const int _step = MinuteUtils.minTimelineSlotMinutes;

  // Keep an imported or previously saved value, even if it is off the grid.
  List<int> _minutes() => <int>{
    minute,
    for (
      int time = ((minMinute + _step - 1) ~/ _step) * _step;
      time <= maxMinute;
      time += _step
    )
      time,
  }.toList()..sort();

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Row(
      children: <Widget>[
        Text(label, style: textTheme.bodySmall),
        SizedBox(width: touchTarget ? tokens.space3 : tokens.space1),
        if (touchTarget)
          Expanded(
            child: Semantics(
              label: '$label时间',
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
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    key: ValueKey<String>('editor_${label}_minute'),
                    isExpanded: true,
                    value: minute,
                    menuMaxHeight: 320,
                    elevation: 0,
                    dropdownColor: tokens.bgSurface,
                    style: AppTheme.tabular(textTheme.bodyMedium!),
                    items: <DropdownMenuItem<int>>[
                      for (final int option in _minutes())
                        DropdownMenuItem<int>(
                          value: option,
                          child: Text(MinuteUtils.formatMinuteOfDay(option)),
                        ),
                    ],
                    onChanged: (int? next) {
                      if (next != null && next != minute) onPick(next);
                    },
                  ),
                ),
              ),
            ),
          )
        else ...<Widget>[
          LinearSurfaceButton(
            icon: Icons.remove,
            compact: true,
            onTap: minute - _step >= minMinute
                ? () => onPick(minute - _step)
                : null,
          ),
          Expanded(
            child: Center(
              child: Text(
                MinuteUtils.formatMinuteOfDay(minute),
                style: AppTheme.tabular(textTheme.bodyMedium!),
              ),
            ),
          ),
          LinearSurfaceButton(
            icon: Icons.add,
            compact: true,
            onTap: minute + _step <= maxMinute
                ? () => onPick(minute + _step)
                : null,
          ),
        ],
      ],
    );
  }
}
