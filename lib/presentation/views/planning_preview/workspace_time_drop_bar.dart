import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/planning_drop_service.dart';
import 'preview_controller.dart';
import 'workspace_reschedule.dart';
import 'workspace_task_drag.dart';

/// Cover the toolbar, never the canvas. Replacing the toolbar in the layout
/// would reframe the graph and move the target out from under the pointer.
class WorkspaceTimeDropBar extends StatelessWidget {
  const WorkspaceTimeDropBar({
    super.key,
    required this.controller,
    required this.child,
  });
  final WorkspaceTreeController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!controller.byTime) return child;
    final t = context.tokens;
    return ValueListenableBuilder<TaskItem?>(
      valueListenable: controller.draggingTask,
      child: child,
      builder: (_, task, toolbar) {
        return Stack(
          children: [
            IgnorePointer(
              ignoring: task != null,
              child: ExcludeSemantics(excluding: task != null, child: toolbar!),
            ),
            if (task != null)
              Positioned.fill(
                child: ColoredBox(
                  key: const ValueKey('workspace-time-drop-bar'),
                  color: t.bgSurface,
                  child: LayoutBuilder(
                    builder: (_, bounds) {
                      final options = const PlanningDropService().shortcuts(
                        task.granularity,
                        controller.data.today,
                      );
                      final showHint = bounds.maxWidth >= 840;
                      return Padding(
                        padding: EdgeInsets.all(t.space1),
                        child: Row(
                          spacing: t.space1,
                          children: [
                            if (showHint)
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: t.space3,
                                ),
                                child: Text(
                                  '拖到这里改期',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 720,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    spacing: t.space1,
                                    children: [
                                      for (final option in options)
                                        Expanded(
                                          flex: option.period == null ? 5 : 4,
                                          child: _Shortcut(
                                            option: option,
                                            task: task,
                                            onDrop: (data) {
                                              if (!data.matches(controller)) {
                                                return;
                                              }
                                              unawaited(
                                                rescheduleByDrop(
                                                  context,
                                                  controller,
                                                  task,
                                                  shortcut: option,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (bounds.maxWidth >= 1080)
                              Expanded(
                                child: Text(
                                  '也可拖到高亮节点 · 松开后确认',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: t.textSecondary),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.option,
    required this.task,
    required this.onDrop,
  });
  final TimeDropShortcut option;
  final TaskItem task;
  final ValueChanged<WorkspaceDragData> onDrop;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final period = option.period;
    final same = task.periodKey == period;
    return DragTarget<WorkspaceDragData>(
      key: ValueKey('time-drop-${period ?? 'picker'}'),
      onWillAcceptWithDetails: (details) => details.data.task == task,
      onAcceptWithDetails: (d) => onDrop(d.data),
      builder: (context, incoming, _) {
        final hover = incoming.isNotEmpty;
        final color = same
            ? hover
                  ? t.semanticOverdue
                  : t.textMuted
            : hover
            ? t.bgSurface
            : t.accentPrimary;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: same
                ? hover
                      ? t.semanticOverdueBg
                      : t.bgCanvas
                : hover
                ? t.accentPrimary
                : t.bgSelected,
            borderRadius: BorderRadius.circular(t.radiusMd),
            border: Border.all(
              color: hover && same
                  ? t.semanticOverdue
                  : same
                  ? t.borderSubtle
                  : t.accentPrimary,
              width: t.borderWidth,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.all(t.space1),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      option.label,
                      style: style.titleSmall?.copyWith(color: color),
                    ),
                    if (period != null)
                      Text(
                        same && hover ? '当前安排' : period,
                        style: AppTheme.tabular(
                          style.bodySmall!.copyWith(color: color),
                        ),
                      )
                    else
                      Icon(Icons.date_range_outlined, size: 14, color: color),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
