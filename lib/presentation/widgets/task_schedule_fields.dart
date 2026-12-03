import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import 'linear_surface_button.dart';
import 'task_schedule_minute_field.dart';

/// Optional schedule + reminder offset editor embedded inside [TaskEditorDialog]
/// for DAY tasks.
class TaskScheduleFields extends StatelessWidget {
  const TaskScheduleFields({
    super.key,
    required this.startMinute,
    required this.endMinute,
    required this.remindOffsetMinutes,
    required this.onChanged,
    this.touchTarget = false,
  });

  final int? startMinute;
  final int? endMinute;
  final int? remindOffsetMinutes;
  final void Function(int? start, int? end, int? remindOffset) onChanged;
  final bool touchTarget;

  static const List<int> _presetRemindOffsets = <int>[0, 5, 10, 15, 30, 60];

  bool get _hasSchedule => startMinute != null && endMinute != null;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    if (!_hasSchedule) {
      final List<Widget> addSchedule = <Widget>[
        Text('日时间排期', style: textTheme.bodySmall),
        if (!touchTarget) const Spacer(),
        LinearSurfaceButton(
          key: const ValueKey<String>('editor_enable_schedule'),
          icon: Icons.schedule_outlined,
          label: '添加排期（默认 30 分钟）',
          compact: true,
          touchTarget: touchTarget,
          onTap: () => onChanged(540, 570, null),
        ),
      ];
      return touchTarget
          ? Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: tokens.space2,
              runSpacing: tokens.space2,
              children: addSchedule,
            )
          : Row(children: addSchedule);
    }

    final int start = startMinute!;
    final int end = endMinute!;
    final Widget startField = TaskScheduleMinuteField(
      label: '开始',
      minute: start,
      minMinute: MinuteUtils.minStartMinute,
      maxMinute: touchTarget
          ? MinuteUtils.maxEndMinute - MinuteUtils.minTimelineSlotMinutes
          : MinuteUtils.maxStartMinute,
      touchTarget: touchTarget,
      onPick: (int nextStart) {
        final int earliestEnd = nextStart + MinuteUtils.minTimelineSlotMinutes;
        final bool adjust = touchTarget ? end < earliestEnd : end <= nextStart;
        final int nextEnd = adjust
            ? (nextStart + MinuteUtils.defaultTimelineDurationMinutes).clamp(
                touchTarget ? earliestEnd : nextStart + 1,
                MinuteUtils.maxEndMinute,
              )
            : end;
        onChanged(nextStart, nextEnd, remindOffsetMinutes);
      },
    );
    final Widget endField = TaskScheduleMinuteField(
      label: '结束',
      minute: end,
      minMinute: start + MinuteUtils.minTimelineSlotMinutes,
      maxMinute: MinuteUtils.maxEndMinute,
      touchTarget: touchTarget,
      onPick: (int nextEnd) => onChanged(start, nextEnd, remindOffsetMinutes),
    );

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
                touchTarget: touchTarget,
                onTap: () => onChanged(null, null, null),
              ),
            ],
          ),
          SizedBox(height: tokens.space2),
          if (touchTarget) ...<Widget>[
            startField,
            SizedBox(height: tokens.space2),
            endField,
          ] else
            Row(
              children: <Widget>[
                Expanded(child: startField),
                SizedBox(width: tokens.space2),
                Expanded(child: endField),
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
                    constraints: touchTarget
                        ? const BoxConstraints(minHeight: 48)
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
                            child: Text(offset == 0 ? '准点提醒' : '提前 $offset 分钟'),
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
