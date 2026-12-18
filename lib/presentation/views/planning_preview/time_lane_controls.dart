import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

/// Fetch only the selected task's chain on demand. The latest actual
/// occurrence can be different from the task's first period after many moves.
class TimeLaneVisit extends StatelessWidget {
  const TimeLaneVisit({
    super.key,
    required this.controller,
    required this.touch,
    this.showLabel = false,
  });
  final WorkspaceTreeController controller;
  final bool touch;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final task = c.data.tasks[c.selected?.taskId];
    if (task == null) return const SizedBox.shrink();
    Widget button(PlanRecord? destination) {
      final past = destination == null;
      final title = past ? '定位当前安排' : '查看原安排';
      return Padding(
        padding: EdgeInsets.only(left: context.tokens.space2),
        child: LinearSurfaceButton(
          key: const ValueKey('time-visit'),
          icon: past ? Icons.my_location : Icons.history,
          label: touch && !showLabel ? null : title,
          tooltip: title,
          compact: true,
          touchTarget: touch,
          onTap: () => c.locate(task, record: destination),
        ),
      );
    }

    if (c.selected?.record != null) return button(null);
    // Creation and editing also create revisions. Only changes of period
    // yield a historical arrangement that can be visited.
    if (task.planRevisionId == null) return const SizedBox.shrink();
    return FutureBuilder<PlanningSnapshot>(
      key: ValueKey((task.id, task.planRevisionId)),
      future: c.selectionHistory(task),
      builder: (_, snapshot) {
        final latest = snapshot.data?.recordsFor(task.id).lastOrNull;
        return latest == null ? const SizedBox.shrink() : button(latest);
      },
    );
  }
}

String timeLaneSummary(WorkspaceTreeController c) => [
  '${c.matches.length} 项${c.onlyMonth ? '当月' : ''}任务',
  if (c.references > 0) '${c.references} 项上级参考',
  if (c.closedArrangements > 0) '${c.closedArrangements} 条历史',
].join(' · ');

class TimeScopeControls extends StatelessWidget {
  const TimeScopeControls({
    super.key,
    required this.controller,
    required this.compact,
    this.showLabel = false,
  });

  final WorkspaceTreeController controller;
  final bool compact;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = context.tokens;
    List<Widget> choices() => [
      LinearSurfaceButton(
        key: const ValueKey('time-only-month'),
        icon: c.onlyMonth
            ? Icons.check_box_outlined
            : Icons.check_box_outline_blank,
        label: '仅看该月',
        tooltip: c.onlyMonth ? '取消后显示全部月份的任务' : '仅显示所选月份，切换月份时自动开启',
        compact: !compact,
        touchTarget: compact,
        isActive: c.onlyMonth,
        onTap: () => c.setTimeScope(onlyMonth: !c.onlyMonth),
      ),
      LinearSurfaceButton(
        key: const ValueKey('time-keep-parents'),
        icon: c.keepParents
            ? Icons.check_box_outlined
            : Icons.check_box_outline_blank,
        label: '保留上级',
        compact: !compact,
        touchTarget: compact,
        isActive: c.onlyMonth && c.keepParents,
        onTap: c.onlyMonth
            ? () => c.setTimeScope(keepParents: !c.keepParents)
            : null,
      ),
    ];
    if (!compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: t.space1,
        children: choices(),
      );
    }
    return LinearSurfaceButton(
      key: const ValueKey('time-scope'),
      icon: c.onlyMonth ? Icons.calendar_month : Icons.all_inclusive,
      tooltip: '时间范围',
      label: showLabel ? (c.onlyMonth ? '仅看该月' : '全部月份') : null,
      compact: true,
      touchTarget: true,
      isActive: c.onlyMonth,
      onTap: () => showDialog<void>(
        context: context,
        builder: (dialog) => PlanningDialog(
          child: ListenableBuilder(
            listenable: c,
            builder: (_, _) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: t.space2,
                children: [
                  Text(
                    '时间范围 · ${c.monthKey}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(timeLaneSummary(c)),
                  if (!c.onlyMonth)
                    Text(
                      '切换月份后，将恢复仅看该月。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ...choices(),
                  LinearSurfaceButton(
                    label: '完成',
                    isPrimary: true,
                    touchTarget: true,
                    onTap: () => Navigator.pop(dialog),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
