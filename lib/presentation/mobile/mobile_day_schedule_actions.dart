import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/task_schedule_fields.dart';
import '../widgets/task_workflow_helper.dart';

class MobileDayScheduleActions {
  const MobileDayScheduleActions(this._workflow);

  final TaskWorkflowHelper _workflow;

  Future<void> pickFor(TaskItem task) async {
    final BuildContext context = _workflow.context;
    final AppTokens tokens = context.tokens;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      elevation: 0,
      backgroundColor: tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      builder: (_) => _ScheduleSheet(task: task, workflow: _workflow),
    );
  }

  Future<void> apply(TaskItem task, int? start, int? end) async {
    if (start == null || end == null) {
      await _workflow.unscheduleTaskWithUndo(task);
    } else {
      await _workflow.scheduleTaskWithUndo(task, start, end);
    }
  }
}

class _ScheduleSheet extends StatefulWidget {
  const _ScheduleSheet({required this.task, required this.workflow});

  final TaskItem task;
  final TaskWorkflowHelper workflow;

  @override
  State<_ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<_ScheduleSheet> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  int? _start = 540;
  int? _end = 570;
  int? _reminder;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    final int? start = _start;
    final int? end = _end;
    if (start == null || end == null) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final bool saved = await widget.workflow.scheduleTaskWithUndo(
      widget.task,
      start,
      end,
      reminder: _reminder,
      confirmContext: context,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final int? start = _start;
    final int? end = _end;
    return PopScope<void>(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Form(
            key: _form,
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
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      tooltip: '关闭时间选择',
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  widget.task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: tokens.space3),
                TaskScheduleFields(
                  startMinute: start,
                  endMinute: end,
                  remindOffsetMinutes: _reminder,
                  touchTarget: true,
                  onChanged: (int? start, int? end, int? reminder) =>
                      setState(() {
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
                    label: _saving ? '保存中…' : '保存排期',
                    isPrimary: true,
                    touchTarget: true,
                    onTap: _saving || start == null || end == null
                        ? null
                        : _save,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
