import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/plan_event.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/task_schedule_fields.dart';
import 'planning_dialog.dart';

Future<PlanSchedule?> choosePlanningSchedule(
  BuildContext context,
  TaskItem task,
) {
  final form = GlobalKey<FormState>();
  var schedule = scheduleOf(task);
  return showDialog<PlanSchedule>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) {
        final t = context.tokens;
        final style = Theme.of(context).textTheme;
        final touch = MediaQuery.sizeOf(context).width < 960;
        return PlanningDialog(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('调整时段', style: style.titleMedium),
                SizedBox(height: t.space1),
                Text(
                  '${task.periodKey} · ${task.title}',
                  style: AppTheme.tabular(style.bodySmall!),
                ),
                SizedBox(height: t.space3),
                TaskScheduleFields(
                  startMinute: schedule.start,
                  endMinute: schedule.end,
                  remindOffsetMinutes: schedule.remind,
                  touchTarget: touch,
                  onChanged: (start, end, remind) => update(
                    () => schedule = (start: start, end: end, remind: remind),
                  ),
                ),
                SizedBox(height: t.space3),
                Text('预览版保留提醒设置，不发送系统通知。', style: style.bodySmall),
                SizedBox(height: t.space3),
                Wrap(
                  spacing: t.space2,
                  alignment: WrapAlignment.end,
                  children: [
                    LinearSurfaceButton(
                      label: '取消',
                      touchTarget: touch,
                      onTap: () => Navigator.pop(dialog),
                    ),
                    LinearSurfaceButton(
                      label: '保存时段',
                      isPrimary: true,
                      touchTarget: touch,
                      onTap: () {
                        if (form.currentState!.validate()) {
                          Navigator.pop(dialog, schedule);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
