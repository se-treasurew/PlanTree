import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import 'linear_surface_button.dart';
import 'task_schedule_minute_field.dart';
import 'task_schedule_reminder_field.dart';

/// Optional schedule and reminder fields for a day task. The host validates
/// its enclosing [Form] before saving, including when the input has focus.
class TaskScheduleFields extends StatefulWidget {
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

  @override
  State<TaskScheduleFields> createState() => _TaskScheduleFieldsState();
}

class _TaskScheduleFieldsState extends State<TaskScheduleFields> {
  late final TextEditingController _start;
  late final TextEditingController _end;

  bool get _hasSchedule =>
      widget.startMinute != null && widget.endMinute != null;
  int? get _startMinute => MinuteUtils.tryParseTimeInput(_start.text);
  int? get _endMinute => MinuteUtils.tryParseTimeInput(_end.text, isEnd: true);

  static String _format(int? minute) =>
      minute == null ? '' : MinuteUtils.formatMinuteOfDay(minute);

  @override
  void initState() {
    super.initState();
    _start = TextEditingController(text: _format(widget.startMinute));
    _end = TextEditingController(text: _format(widget.endMinute));
  }

  @override
  void didUpdateWidget(TaskScheduleFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasSchedule) return;
    if (widget.startMinute != oldWidget.startMinute &&
        widget.startMinute != _startMinute) {
      _start.text = _format(widget.startMinute);
    }
    if (widget.endMinute != oldWidget.endMinute &&
        widget.endMinute != _endMinute) {
      _end.text = _format(widget.endMinute);
    }
  }

  @override
  void dispose() {
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  void _publishTime() {
    setState(() {});
    final int? start = _startMinute;
    final int? end = _endMinute;
    if (start != null && end != null && end > start) {
      widget.onChanged(start, end, widget.remindOffsetMinutes);
    }
  }

  void _pickStart(int start) {
    final bool changed = start != _startMinute;
    _start.text = _format(start);
    final int? end = _endMinute;
    final int minimumEnd = widget.touchTarget
        ? start + MinuteUtils.minTimelineSlotMinutes
        : start + 1;
    if (changed && end != null && end < minimumEnd) {
      _end.text = _format(
        (start + MinuteUtils.defaultTimelineDurationMinutes).clamp(
          MinuteUtils.minEndMinute,
          MinuteUtils.maxEndMinute,
        ),
      );
    }
    _publishTime();
  }

  String? _validateEnd(String? _) {
    final int? end = _endMinute;
    final int? start = _startMinute;
    if (end == null) return '请输入 00:01–24:00';
    if (start != null && end <= start) return '须晚于开始时间';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool touchTarget = widget.touchTarget;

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
          onTap: () => widget.onChanged(540, 570, null),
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

    final int start = _startMinute ?? widget.startMinute!;
    final int end = _endMinute ?? widget.endMinute!;
    final Widget startField = TaskScheduleMinuteField(
      label: '开始',
      controller: _start,
      minute: start,
      minMinute: MinuteUtils.minStartMinute,
      maxMinute: touchTarget
          ? MinuteUtils.maxEndMinute - MinuteUtils.minTimelineSlotMinutes
          : MinuteUtils.maxStartMinute,
      touchTarget: touchTarget,
      onEdited: _publishTime,
      validator: (_) => _startMinute == null ? '请输入 00:00–23:59' : null,
      onPick: _pickStart,
    );
    final Widget endField = TaskScheduleMinuteField(
      label: '结束',
      controller: _end,
      minute: end,
      minMinute: start + 1,
      maxMinute: MinuteUtils.maxEndMinute,
      touchTarget: touchTarget,
      onEdited: _publishTime,
      validator: _validateEnd,
      onPick: (int nextEnd) {
        _end.text = _format(nextEnd);
        _publishTime();
      },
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
                onTap: () => widget.onChanged(null, null, null),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: startField),
                SizedBox(width: tokens.space2),
                Expanded(child: endField),
              ],
            ),
          SizedBox(height: tokens.space2),
          TaskScheduleReminderField(
            touchTarget: touchTarget,
            offset: widget.remindOffsetMinutes,
            onChanged: (int? offset) =>
                widget.onChanged(widget.startMinute, widget.endMinute, offset),
          ),
        ],
      ),
    );
  }
}
