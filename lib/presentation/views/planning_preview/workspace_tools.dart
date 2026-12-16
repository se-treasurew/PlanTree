import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_edit.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_dialog.dart';
import 'planning_workflow.dart';
import 'preview_controller.dart';
import 'workspace_edit_preview.dart';
import 'workspace_edit_workflow.dart';
import 'workspace_search.dart';

class WorkspaceTools extends StatelessWidget {
  const WorkspaceTools({
    super.key,
    required this.controller,
    required this.wide,
    required this.touch,
  });
  final WorkspaceTreeController controller;
  final bool wide;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final editor = c.editor;
    Widget command(bool redo) => LinearSurfaceButton(
      tooltip: redo ? '重做' : '撤销',
      icon: redo ? Icons.redo : Icons.undo,
      compact: true,
      touchTarget: touch,
      onTap: editor.receipt != null && editor.redo == redo
          ? () => reverseWorkspace(context, c)
          : null,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: context.tokens.space1,
      children: [
        if (wide) ...[
          if (c.graph)
            LinearSurfaceButton(
              tooltip: '画布快捷键',
              icon: Icons.keyboard_outlined,
              compact: true,
              touchTarget: touch,
              onTap: () => _help(context),
            ),
          command(false),
          command(true),
        ] else if (editor.receipt != null && !editor.multi)
          command(editor.redo),
        LinearSurfaceButton(
          tooltip: '搜索定位',
          icon: Icons.search,
          label: wide ? '搜索' : null,
          compact: true,
          touchTarget: touch,
          onTap: () => searchWorkspace(context, c),
        ),
        SizedBox(
          width: !wide && touch ? context.tokens.touchTargetMin : null,
          child: LinearSurfaceButton(
            key: const ValueKey('workspace-multi'),
            tooltip: editor.multi ? '退出多选' : '多选',
            icon: wide ? Icons.checklist : null,
            label: editor.multi ? '退出' : '多选',
            compact: true,
            touchTarget: touch,
            isActive: editor.multi,
            onTap: editor.toggle,
          ),
        ),
      ],
    );
  }

  Future<void> _help(BuildContext context) => showDialog<void>(
    context: context,
    builder: (dialog) => PlanningDialog(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: context.tokens.space2,
        children: [
          Text('画布快捷键', style: Theme.of(context).textTheme.titleMedium),
          const Text('先点击树形图。输入文字、列表和经典树图保留各自操作。'),
          const Text('V  多选或退出，拖空白框选\nCtrl + 单击  增减选择，Shift + 单击  连选'),
          const Text('双击  改标题，右键  打开菜单\n空格 + 拖动、中键或右键拖动  平移'),
          const Text('N  新建，Tab  添加下级，Enter  添加同级\nL  更换上级，D  顺延'),
          const Text('Ctrl + F  搜索，F  定位选中，Home  全览'),
          const Text('Ctrl + Z  撤销，Ctrl + Y  重做，Esc  取消'),
          LinearSurfaceButton(label: '知道了', onTap: () => Navigator.pop(dialog)),
        ],
      ),
    ),
  );
}

class WorkspaceMultiBar extends StatelessWidget {
  const WorkspaceMultiBar({super.key, required this.controller});
  final WorkspaceTreeController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final editor = c.editor;
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final phone = Theme.of(context).platform == TargetPlatform.android;
    return ColoredBox(
      color: t.bgSelected,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.space1, horizontal: t.space2),
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide =
                bounds.maxWidth >= 760 &&
                MediaQuery.textScalerOf(context).scale(12) <= 16;
            final count = editor.count;
            final touch = phone || !wide;
            return Row(
              spacing: t.space1,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      count == 0 ? '请选择任务' : '已选 $count 项',
                      style: AppTheme.tabular(
                        style.titleSmall!.copyWith(color: t.accentPrimary),
                      ),
                    ),
                  ),
                ),
                if (wide)
                  Text(
                    phone || !c.graph
                        ? '点选任务，可再次点选取消'
                        : '拖空白框选 · Ctrl 增减 · Shift 连选 · 空格平移',
                    style: style.bodySmall,
                  ),
                for (final kind in [
                  EditKind.reparent,
                  EditKind.reschedule,
                  EditKind.defer,
                  EditKind.order,
                ])
                  SizedBox(
                    width: bounds.maxWidth < 360 ? t.touchTargetMin : null,
                    child: LinearSurfaceButton(
                      label: kind.label,
                      tooltip: '批量${kind.label}',
                      compact: true,
                      touchTarget: touch,
                      onTap: count == 0
                          ? null
                          : () => runWorkspaceEdit(context, c, kind),
                    ),
                  ),
                LinearSurfaceButton(
                  icon: Icons.close,
                  tooltip: '结束多选',
                  compact: true,
                  touchTarget: touch,
                  onTap: editor.toggle,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class WorkspaceSelectionPanel extends StatelessWidget {
  const WorkspaceSelectionPanel({super.key, required this.controller});
  final WorkspaceTreeController controller;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final ids = controller.editor.ids.toList();
    return ColoredBox(
      color: t.bgSurface,
      child: ListView.builder(
        padding: EdgeInsets.all(t.space3),
        itemCount: ids.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('所选任务', style: style.titleMedium),
                SizedBox(height: t.space2),
                Text(
                  '只选择当前任务。改挂保留分支，改期保留上级。确认前可查看每一项变化。',
                  style: style.bodySmall?.copyWith(color: t.textSecondary),
                ),
                SizedBox(height: t.space3),
              ],
            );
          }
          final item = controller.data.tasks[ids[i - 1]]!;
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${item.periodKey} · ${item.status.label}',
                      style: AppTheme.tabular(style.bodySmall!),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                tooltip: '从选择中移除',
                onPressed: () => controller.editor.pick(item.id),
              ),
            ],
          );
        },
      ),
    );
  }
}
