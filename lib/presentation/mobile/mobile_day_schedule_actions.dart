import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../../domain/repositories/task_repository.dart';
import '../providers/day_view_providers.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_schedule_fields.dart';
import '../widgets/task_workflow_helper.dart';

typedef _PickedSchedule = ({int start, int end, int? reminder});

class MobileDayScheduleActions {
  const MobileDayScheduleActions(this._workflow, this._actions);

  final TaskWorkflowHelper _workflow;
  final TaskActionsController _actions;

  Future<void> pickFor(TaskItem task) async {
    final BuildContext context = _workflow.context;
    final AppTokens tokens = context.tokens;
    final _PickedSchedule? result = await showModalBottomSheet<_PickedSchedule>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      elevation: 0,
      backgroundColor: tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      builder: (_) => _ScheduleSheet(task: task),
    );
    if (result != null && context.mounted) {
      await apply(task, result.start, result.end, reminder: result.reminder);
    }
  }

  Future<void> apply(
    TaskItem task,
    int? start,
    int? end, {
    Object? reminder = unsetField,
  }) async {
    final bool clear = start == null || end == null;
    final String message = clear
        ? '已取消排期'
        : '已排期至 ${PeriodFormatters.formatScheduleRange(start, end)}';
    TaskItem? committed;
    await _workflow.runAction(
      () async {
        committed = await _actions.updateTask(
          UpdateTaskInput(
            taskId: task.id,
            startMinute: start,
            endMinute: end,
            remindOffsetMinutes: reminder,
            clearSchedule: clear,
            expectedSchedule: task,
          ),
        );
      },
      successMessage: message,
      actionLabel: '撤销',
      onAction: () {
        final TaskItem? expected = committed;
        if (expected == null || !_workflow.context.mounted) return;
        unawaited(
          _workflow.runAction(
            () => _actions.updateTask(
              UpdateTaskInput(
                taskId: task.id,
                startMinute: task.startMinute,
                endMinute: task.endMinute,
                remindOffsetMinutes: task.remindOffsetMinutes,
                clearSchedule: !task.isScheduled,
                expectedSchedule: expected,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScheduleSheet extends StatefulWidget {
  const _ScheduleSheet({required this.task});

  final TaskItem task;

  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  int? _start = 540;
  int? _end = 570;
  int? _reminder;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final int? start = _start;
    final int? end = _end;
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.all(tokens.space4),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '安排时间',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: '关闭时间选择',
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(widget.task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          SizedBox(height: tokens.space3),
          TaskScheduleFields(
            startMinute: start,
            endMinute: end,
            remindOffsetMinutes: _reminder,
            touchTarget: true,
            onChanged: (int? start, int? end, int? reminder) => setState(() {
              _start = start;
              _end = end;
              _reminder = reminder;
            }),
          ),
          SizedBox(height: tokens.space3),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: LinearSurfaceButton(
              key: const ValueKey<String>('mobile_schedule_save'),
              label: '保存排期',
              isPrimary: true,
              touchTarget: true,
              onTap: start == null || end == null
                  ? null
                  : () => Navigator.of(context).pop<_PickedSchedule>((
                      start: start,
                      end: end,
                      reminder: _reminder,
                    )),
            ),
          ),
        ],
      ),
    );
  }
}
