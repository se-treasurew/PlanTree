import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_actions.dart';
import 'planning_event_dialog.dart';
import 'preview_controller.dart';
import 'preview_controls.dart';
import 'preview_history.dart';
import 'preview_label.dart';
import 'workspace_task_buttons.dart';

class PreviewInspector extends StatelessWidget {
  const PreviewInspector({
    super.key,
    required this.controller,
    required this.onCreate,
    required this.onDefer,
    required this.onClose,
    required this.onAction,
    this.sheet = false,
  });
  final PreviewController controller;
  final ValueChanged<TreeDisplayNode?> onCreate;
  final ValueChanged<TaskItem> onDefer;
  final VoidCallback onClose;
  final void Function(TreeDisplayNode, PlanningAction) onAction;
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final node = controller.selected;
    final data = controller.data;
    final task = data.tasks[node?.taskId];
    final record = node?.record;
    final path = record?.path ?? (task == null ? [] : data.pathFor(task));
    final style = Theme.of(context).textTheme;
    final small = AppTheme.tabular(
      style.bodySmall!.copyWith(color: t.textSecondary),
    );
    final divider = Divider(
      height: t.space6,
      thickness: t.borderWidth,
      color: t.borderSubtle,
    );
    final label = node == null
        ? null
        : PreviewLabel.forNode(node, data.today, t);
    final overdue =
        task != null &&
        const TaskLifecycleService().isOverdue(task, data.today);
    void go(VoidCallback action) {
      if (sheet) onClose();
      action();
    }

    final navigation = [
      if (controller case final WorkspaceTreeController c
          when c.layout.active && sheet)
        CanvasLockButton(layout: c.layout, touch: sheet, onClose: onClose),
      if (task != null) ...taskNavigation(controller, task, record, sheet, go),
    ];

    return ColoredBox(
      color: t.bgSurface,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.only(left: t.space4, right: t.space1),
            child: Row(
              children: [
                Icon(Icons.tune, size: 16, color: t.textSecondary),
                SizedBox(width: t.space2),
                Expanded(
                  child: Text(
                    record != null ? '历史安排 · 只读' : '节点详情',
                    style: style.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: '收起详情',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          Divider(
            height: t.borderWidth,
            thickness: t.borderWidth,
            color: t.borderSubtle,
          ),
          Expanded(
            child: ListView(
              key: ValueKey('inspector-${node?.nodeId}'),
              padding: EdgeInsets.all(t.space4),
              children: [
                if (node == null || label == null) ...[
                  Text('选择一个节点', style: style.titleMedium),
                  SizedBox(height: t.space2),
                  Text('点击任务查看它的目标路径、当前安排和顺延记录。', style: small),
                ] else ...[
                  Row(
                    children: [
                      Icon(label.icon, color: label.color, size: 16),
                      SizedBox(width: t.space2),
                      Expanded(
                        child: Text(
                          label.type,
                          style: small.copyWith(color: label.color),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: t.space2),
                  Text(node.title, style: AppTheme.tabular(style.titleMedium!)),
                  PlanningContextInfo(node, task),
                  if (task != null) ...[
                    SizedBox(height: t.space2),
                    Text(
                      path.isEmpty ? '独立任务' : path.join('  ›  '),
                      style: small,
                    ),
                    divider,
                    if (record != null) ...[
                      Text(
                        '${record.origin}  →  ${record.destination}',
                        style: small.copyWith(color: t.textPrimary),
                      ),
                      SizedBox(height: t.space1),
                      Text(
                        '${record.wasOverdue ? '曾逾期' : record.description} · 此安排已结束',
                        style: small.copyWith(color: label.color),
                      ),
                      SizedBox(height: t.space3),
                    ],
                    Text('当前安排', style: style.titleSmall),
                    SizedBox(height: t.space2),
                    Text(
                      '${task.periodKey}  ·  ${overdue ? '逾期' : task.status.label}',
                      style: small.copyWith(
                        color: overdue ? t.semanticOverdue : t.textPrimary,
                        fontSize: 14,
                      ),
                    ),
                    if (task.note case final note? when record == null) ...[
                      SizedBox(height: t.space2),
                      SelectableText(note, style: small),
                    ],
                  ] else ...[
                    SizedBox(height: t.space2),
                    if (node.goal?.note case final note?)
                      SelectableText(note, style: small),
                    if (node.kind != DisplayKind.archive)
                      Text(
                        node.kind == DisplayKind.period
                            ? '时间分组 · ${node.period}'
                            : node.goal?.isArchived == true
                            ? '已归档，仍保留已有任务。恢复后可继续添加。'
                            : node.kind == DisplayKind.goal
                            ? '没有固定周期，可直接添加不同粒度的任务。'
                            : '不需要预先设置上级，也能安排自己的任务。',
                        style: small,
                      ),
                  ],
                  SizedBox(height: t.space4),
                  Semantics(
                    explicitChildNodes: true,
                    child: Wrap(
                      spacing: t.space2,
                      runSpacing: t.space2,
                      children: [
                        ...navigation,
                        if (controller case final WorkspaceTreeController c
                            when c.tasksOnly)
                          ...taskButtons(c, node, sheet, go, onCreate),
                        if (data.isLocal)
                          for (final action in planningActions(
                            node,
                            workspace: controller is WorkspaceTreeController,
                          ))
                            LinearSurfaceButton(
                              label: action.label,
                              touchTarget: sheet,
                              isDanger: action == PlanningAction.delete,
                              onTap: () => go(() => onAction(node, action)),
                            ),
                        if (controller is WorkspaceTreeController &&
                            node.kind == DisplayKind.period)
                          LinearSurfaceButton(
                            label: '在此周期新建',
                            icon: Icons.add,
                            touchTarget: sheet,
                            onTap: () => go(() => onCreate(node)),
                          ),
                        if (data.isTrial && node.task?.isTodo == true)
                          LinearSurfaceButton(
                            label: '试用顺延',
                            icon: Icons.redo,
                            touchTarget: sheet,
                            onTap: () => go(() => onDefer(task!)),
                          ),
                        if (!data.readOnly &&
                            (node.goal?.canAddTasks == true ||
                                (node.task != null &&
                                    node.archivedBy == null &&
                                    node.scale != Granularity.day)))
                          LinearSurfaceButton(
                            label: '添加下级任务',
                            icon: Icons.add,
                            touchTarget: sheet,
                            onTap: () => go(() => onCreate(node)),
                          ),
                        if (node.children.isNotEmpty)
                          LinearSurfaceButton(
                            label: controller.folded.contains(node.nodeId)
                                ? '展开分支'
                                : '折叠分支',
                            touchTarget: sheet,
                            onTap: () => go(() => controller.toggleFold(node)),
                          ),
                      ],
                    ),
                  ),
                  if (task != null) ...[
                    divider,
                    PreviewHistory(
                      key: ValueKey((task.id, task.planRevisionId)),
                      task: task,
                      controller: controller,
                      go: go,
                    ),
                  ],
                ],
                divider,
                Text(controller.sourceHint, style: small),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
