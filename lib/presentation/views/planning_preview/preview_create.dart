import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'preview_controller.dart';

Future<void> deferTrial(
  BuildContext context,
  PreviewController c,
  TaskItem task,
) async {
  final result = await showTargetPeriodPickerDialog(
    context,
    granularity: task.granularity,
    initialPeriodKey: const TaskLifecycleService().suggestedDeferTarget(
      task,
      c.data.today,
    ),
    today: c.data.today,
    title: '试用顺延',
    strictlyAfterPeriodKey: task.periodKey,
  );
  if (!context.mounted || result == null) return;
  c.defer(task, result);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(elevation: 0, content: Text('已顺延至 $result，原安排保留在时间树中。')),
    );
}

/// Create a temporary goal or a task in the in-memory example only.
Future<void> showTrialComposer(
  BuildContext context,
  PreviewController controller, {
  TreeDisplayNode? parent,
}) async {
  if (controller.data.readOnly) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _Composer(controller: controller, parent: parent),
  );
}

class _Composer extends StatefulWidget {
  const _Composer({required this.controller, this.parent});
  final PreviewController controller;
  final TreeDisplayNode? parent;
  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final text = TextEditingController();
  late final choices = Granularity.values.reversed
      .where((g) => widget.parent?.scale?.canBeParentOf(g) ?? true)
      .toList();
  late Granularity scale = widget.parent == null
      ? Granularity.day
      : choices.first;
  late String period = _defaultPeriod();
  bool newGoal = false;
  String _defaultPeriod() {
    final c = widget.controller;
    final today = c.data.today;
    final parent = widget.parent?.task;
    if (parent != null) {
      final range = parent.granularity.tryParsePeriodRange(parent.periodKey)!;
      return scale.periodKeyForDate(
        today.isAfter(range.end) || today.isBefore(range.start)
            ? range.start
            : today,
      );
    }
    return scale.periodKeyForDate(
      c.byTime && (today.year != c.month.year || today.month != c.month.month)
          ? c.month
          : today,
    );
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void _save() {
    if (text.text.trim().isEmpty) return;
    if (newGoal) {
      widget.controller.createGoal(text.text);
    } else {
      widget.controller.createTask(
        title: text.text,
        scale: scale,
        period: period,
        parent: widget.parent,
      );
    }
    Navigator.pop(context);
  }

  Future<void> _choosePeriod() async {
    final result = await showTargetPeriodPickerDialog(
      context,
      granularity: scale,
      initialPeriodKey: period,
      today: widget.controller.data.today,
      title: '选择计划周期',
    );
    if (mounted && result != null) setState(() => period = result);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final parent = widget.parent;
    return Dialog(
      elevation: 0,
      backgroundColor: t.bgSurface,
      insetPadding: EdgeInsets.all(t.space3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusLg),
        side: BorderSide(color: t.borderSubtle, width: t.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(t.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                parent == null ? '新建样例' : '添加下级任务',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              SizedBox(height: t.space3),
              if (parent != null)
                Text(
                  '上级  ${parent.title}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                )
              else
                Wrap(
                  spacing: t.space2,
                  runSpacing: t.space1,
                  children: [
                    for (final choice in [false, true])
                      LinearSurfaceButton(
                        label: choice ? '长期目标' : '独立任务',
                        isActive: newGoal == choice,
                        onTap: () => setState(() => newGoal = choice),
                      ),
                  ],
                ),
              SizedBox(height: t.space3),
              TextField(
                key: const ValueKey('trial-title'),
                controller: text,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                autofocus: true,
                maxLength: 120,
                decoration: InputDecoration(
                  hintText: newGoal ? '例如，完成博士学业' : '要做什么？',
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
              if (!newGoal) ...[
                SizedBox(height: t.space3),
                Wrap(
                  spacing: t.space1,
                  runSpacing: t.space1,
                  children: [
                    for (final value in choices)
                      LinearSurfaceButton(
                        label: '${value.label}任务',
                        compact: true,
                        isActive: scale == value,
                        onTap: () => setState(() {
                          scale = value;
                          period = _defaultPeriod();
                        }),
                      ),
                  ],
                ),
                SizedBox(height: t.space2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: LinearSurfaceButton(
                    label: period,
                    icon: Icons.date_range_outlined,
                    onTap: _choosePeriod,
                  ),
                ),
              ],
              SizedBox(height: t.space3),
              Text(
                newGoal ? '长期目标没有固定周期。关闭原型后清空样例改动。' : '仅在本次演示中可见，不写入任务库。',
                style: AppTheme.tabular(
                  Theme.of(context).textTheme.bodySmall!
                      .copyWith(color: t.textSecondary),
                ),
              ),
              SizedBox(height: t.space4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  LinearSurfaceButton(
                    label: '取消',
                    onTap: () => Navigator.pop(context),
                  ),
                  SizedBox(width: t.space2),
                  LinearSurfaceButton(
                    label: '创建',
                    isPrimary: true,
                    onTap: text.text.trim().isEmpty ? null : _save,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
