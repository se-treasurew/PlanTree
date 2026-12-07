import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import 'linear_surface_button.dart';

class TaskScheduleMinuteField extends StatelessWidget {
  const TaskScheduleMinuteField({
    super.key,
    required this.label,
    required this.controller,
    required this.minute,
    required this.minMinute,
    required this.maxMinute,
    required this.onPick,
    required this.onEdited,
    required this.validator,
    required this.touchTarget,
  });

  final String label;
  final TextEditingController controller;
  final int minute;
  final int minMinute;
  final int maxMinute;
  final ValueChanged<int> onPick;
  final VoidCallback onEdited;
  final FormFieldValidator<String> validator;
  final bool touchTarget;

  static const int _step = MinuteUtils.minTimelineSlotMinutes;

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
    final TextStyle timeStyle = AppTheme.tabular(
      Theme.of(context).textTheme.bodyMedium!,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: TextFormField(
            key: ValueKey<String>('editor_${label}_input'),
            controller: controller,
            selectAllOnFocus: true,
            keyboardType: touchTarget
                ? TextInputType.number
                : TextInputType.text,
            textInputAction: TextInputAction.done,
            style: timeStyle,
            decoration: InputDecoration(
              labelText: label,
              hintText: touchTarget ? '如 915' : 'HH:mm',
              errorMaxLines: 3,
            ),
            validator: validator,
            onChanged: (_) => onEdited(),
          ),
        ),
        SizedBox(width: tokens.space1),
        if (touchTarget)
          _quickPicker(tokens, timeStyle)
        else ...<Widget>[
          LinearSurfaceButton(
            icon: Icons.remove,
            tooltip: '$label时间减 15 分钟',
            compact: true,
            onTap: minute - _step >= minMinute && minute - _step <= maxMinute
                ? () => onPick(minute - _step)
                : null,
          ),
          LinearSurfaceButton(
            icon: Icons.add,
            tooltip: '$label时间加 15 分钟',
            compact: true,
            onTap: minute + _step <= maxMinute && minute + _step >= minMinute
                ? () => onPick(minute + _step)
                : null,
          ),
        ],
      ],
    );
  }

  Widget _quickPicker(AppTokens tokens, TextStyle timeStyle) {
    final List<int> options = _minutes();
    return Tooltip(
      message: '快速选择$label时间',
      child: SizedBox(
        width: 48,
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            key: ValueKey<String>('editor_${label}_minute'),
            isExpanded: true,
            value: minute,
            menuWidth: 112,
            menuMaxHeight: 320,
            elevation: 0,
            dropdownColor: tokens.bgSurface,
            style: timeStyle,
            selectedItemBuilder: (_) =>
                List<Widget>.filled(options.length, const SizedBox.shrink()),
            items: <DropdownMenuItem<int>>[
              for (final int option in options)
                DropdownMenuItem<int>(
                  value: option,
                  child: Text(MinuteUtils.formatMinuteOfDay(option)),
                ),
            ],
            onChanged: (int? next) {
              if (next != null) onPick(next);
            },
          ),
        ),
      ),
    );
  }
}
