import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_color.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_parent.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/task_editor_color_field.dart';
import 'planning_dialog.dart';
import 'planning_parent_dialog.dart';
import 'planning_period_field.dart';
import 'planning_save.dart';
import 'preview_controller.dart';

Future<void> openPlanningEditor(
  BuildContext context,
  PreviewController controller, {
  TreeDisplayNode? parent,
  TreeDisplayNode? editing,
  TaskItem? sibling,
  bool goal = false,
  Granularity? initialScale,
}) async {
  if (!controller.data.isLocal || controller.saving) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PlanningEditor(
      controller: controller,
      parent: parent,
      editing: editing,
      initialGoal: goal,
      initialScale: sibling?.granularity ?? initialScale,
      sibling: sibling,
    ),
  );
}

class _PlanningEditor extends StatefulWidget {
  const _PlanningEditor({
    required this.controller,
    this.parent,
    this.editing,
    required this.initialGoal,
    required this.initialScale,
    this.sibling,
  });
  final PreviewController controller;
  final TreeDisplayNode? parent;
  final TreeDisplayNode? editing;
  final bool initialGoal;
  final Granularity? initialScale;
  final TaskItem? sibling;
  @override
  State<_PlanningEditor> createState() => _PlanningEditorState();
}

class _PlanningEditorState extends State<_PlanningEditor> {
  late final title = TextEditingController(text: widget.editing?.title);
  late final note = TextEditingController(
    text: widget.editing?.goal?.note ?? widget.editing?.task?.note,
  );
  late TaskColor? color =
      widget.editing?.goal?.color ?? widget.editing?.task?.color;
  late bool goal = widget.editing?.goal != null || widget.initialGoal;
  late TaskParent parent =
      widget.sibling?.parent ??
      TaskParent.fromIds(
        parentId: widget.parent?.task?.id,
        goalId: widget.parent?.goal?.id,
      );
  bool get inBucket => widget.parent?.kind == DisplayKind.period;
  late Granularity scale = inBucket
      ? widget.parent!.scale!
      : widget.initialScale ??
            (widget.parent == null ? Granularity.day : choices.first);
  late String period =
      widget.sibling?.periodKey ??
      (inBucket
          ? widget.parent!.period!
          : initialPeriod(widget.controller, scale, widget.parent?.task));
  String? error;
  bool busy = false;

  List<Granularity> get choices =>
      planningScales(widget.controller.data.tasks[parent.taskId]);

  @override
  void dispose() {
    title.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (busy || title.text.trim().isEmpty) return;
    final controller = widget.controller;
    final edit = widget.editing;
    final memo = note.text.trim().isEmpty ? null : note.text;
    if (!goal &&
        edit == null &&
        !await confirmParentPeriod(
          context,
          controller.data,
          parent,
          scale,
          period,
        )) {
      return;
    }
    if (!mounted || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await controller.saveEntry(
        goal: goal,
        editing: edit,
        title: title.text,
        note: memo,
        color: color,
        scale: scale,
        period: period,
        parent: parent,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = planningError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final edit = widget.editing;
    return PopScope(
      canPop: !busy,
      child: PlanningDialog(
        child: AbsorbPointer(
          absorbing: busy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                edit != null
                    ? (goal ? '编辑长期目标' : '编辑任务')
                    : widget.sibling != null
                    ? '添加同级任务'
                    : widget.parent == null || inBucket
                    ? '新建'
                    : '添加下级任务',
                style: style.titleMedium,
              ),
              SizedBox(height: t.space3),
              if (edit == null &&
                  widget.parent == null &&
                  widget.sibling == null) ...[
                Wrap(
                  spacing: t.space2,
                  runSpacing: t.space1,
                  children: [
                    for (final isGoal in [false, true])
                      LinearSurfaceButton(
                        label: isGoal ? '长期目标' : '周期任务',
                        isActive: goal == isGoal,
                        onTap: () => setState(() => goal = isGoal),
                      ),
                  ],
                ),
                SizedBox(height: t.space3),
              ],
              TextField(
                key: const ValueKey('planning-title'),
                controller: title,
                autofocus: true,
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
                decoration: InputDecoration(hintText: goal ? '长期目标名称' : '任务名称'),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _save(),
              ),
              SizedBox(height: t.space3),
              if (goal)
                Text('长期目标可以跨年，不设置截止周期。', style: style.bodySmall)
              else if (edit == null)
                PlanningPeriodField(
                  controller: widget.controller,
                  scale: scale,
                  choices: choices,
                  period: period,
                  parent: parent,
                  onParent: (next) => setState(() => parent = next),
                  onScale: (next) => setState(() {
                    scale = next;
                    period = initialPeriod(
                      widget.controller,
                      scale,
                      widget.controller.data.tasks[parent.taskId],
                    );
                  }),
                  onPeriod: (value) => setState(() => period = value),
                )
              else
                Text('任务周期  ${edit.period}', style: style.bodySmall),
              SizedBox(height: t.space3),
              TextField(
                key: const ValueKey('planning-note'),
                controller: note,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(hintText: '备注（可选）'),
                onTapOutside: (_) => FocusScope.of(context).unfocus(),
              ),
              SizedBox(height: t.space3),
              TaskEditorColorField(
                label: goal ? '目标色标' : '任务色标',
                color: color,
                touchTarget:
                    Theme.of(context).platform == TargetPlatform.android,
                onChanged: (value) => setState(() => color = value),
              ),
              if (error != null)
                Text(
                  error!,
                  style: style.bodySmall?.copyWith(color: t.semanticOverdue),
                ),
              SizedBox(height: t.space4),
              PlanningSaveButtons(
                busy: busy,
                editing: edit != null,
                save: title.text.trim().isEmpty ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
