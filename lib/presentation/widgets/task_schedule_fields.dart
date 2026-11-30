import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import 'linear_surface_button.dart';

/// Optional schedule + reminder offset editor embedded inside [TaskEditorDialog]
/// for DAY tasks.
class TaskScheduleFields extends StatelessWidget {
  const TaskScheduleFields({
    super.key,
    required this.startMinute,
    required this.endMinute,
    required this.remindOffsetMinutes,
    required this.onChanged,
  });

  final int? startMinute;
  final int? endMinute;
  final int? remindOffsetMinutes;
  final void Function(int? start, int? end, int? remindOffset) onChanged;

  static const List<int> _presetRemindOffsets = <int>[0, 5, 10, 15, 30, 60];

  bool get _hasSchedule => startMinute != null && endMinute != null;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    if (!_hasSchedule) {
      return Row(
        children: <Widget>[
          Text('日时间排期', style: textTheme.bodySmall),
          const Spacer(),
          LinearSurfaceButton(
            key: const ValueKey<String>('editor_enable_schedule'),
            icon: Icons.schedule_outlined,
            label: '添加排期（默认 30 分钟）',
            compact: true,
            onTap: () => onChanged(540, 570, null),
          ),
        ],
      );
    }

    final int start = startMinute!;
    final int end = endMinute!;

    return Container(
      padding: EdgeInsets.all(tokens.space3),
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('日时间排期', style: textTheme.titleSmall),
              const Spacer(),
              LinearSurfaceButton(
                key: const ValueKey<String>('editor_clear_schedule'),
                label: '清除排期',
                compact: true,
                onTap: () => onChanged(null, null, null),
              ),
            ],
          ),
          SizedBox(height: tokens.space2),
          Row(
            children: <Widget>[
              Expanded(
                child: _MinutePickerField(
                  label: '开始',
                  minute: start,
                  minMinute: MinuteUtils.minStartMinute,
                  maxMinute: MinuteUtils.maxStartMinute,
                  onPick: (int nextStart) {
                    final int nextEnd = end <= nextStart
                        ? (nextStart + 30).clamp(
                            nextStart + 15,
                            MinuteUtils.maxEndMinute,
                          )
                        : end;
                    onChanged(nextStart, nextEnd, remindOffsetMinutes);
                  },
                ),
              ),
              SizedBox(width: tokens.space2),
              Expanded(
                child: _MinutePickerField(
                  label: '结束',
                  minute: end,
                  minMinute: start + 15,
                  maxMinute: MinuteUtils.maxEndMinute,
                  onPick: (int nextEnd) {
                    onChanged(start, nextEnd, remindOffsetMinutes);
                  },
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.space2),
          Row(
            children: <Widget>[
              Text('提醒提前量', style: textTheme.bodySmall),
              SizedBox(width: tokens.space3),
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
                    child: DropdownButton<int?>(
                      isExpanded: true,
                      isDense: true,
                      value: _presetRemindOffsets.contains(remindOffsetMinutes)
                          ? remindOffsetMinutes
                          : null,
                      dropdownColor: tokens.bgSurface,
                      elevation: 0,
                      style: AppTheme.tabular(textTheme.bodySmall!),
                      items: <DropdownMenuItem<int?>>[
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('不提醒'),
                        ),
                        ..._presetRemindOffsets.map(
                          (int offset) => DropdownMenuItem<int?>(
                            value: offset,
                            child: Text(
                              offset == 0 ? '准点提醒' : '提前 $offset 分钟',
                            ),
                          ),
                        ),
                      ],
                      onChanged: (int? nextOffset) {
                        onChanged(start, end, nextOffset);
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MinutePickerField extends StatelessWidget {
  const _MinutePickerField({
    required this.label,
    required this.minute,
    required this.minMinute,
    required this.maxMinute,
    required this.onPick,
  });

  final String label;
  final int minute;
  final int minMinute;
  final int maxMinute;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: <Widget>[
        Text(label, style: textTheme.bodySmall),
        SizedBox(width: tokens.space1),
        LinearSurfaceButton(
          icon: Icons.remove,
          compact: true,
          onTap: minute - 15 >= minMinute ? () => onPick(minute - 15) : null,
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
          onTap: minute + 15 <= maxMinute ? () => onPick(minute + 15) : null,
        ),
      ],
    );
  }
}
