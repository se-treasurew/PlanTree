import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/services/planning_filter_service.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_editor.dart';
import 'preview_controller.dart';
import 'workspace_create_menu.dart';

class PlanningEmpty extends StatelessWidget {
  const PlanningEmpty({
    super.key,
    required this.controller,
    required this.onSource,
  });
  final PreviewController controller;
  final VoidCallback onSource;

  @override
  Widget build(BuildContext context) {
    final data = controller.data;
    final live = controller is WorkspaceTreeController
        ? controller as WorkspaceTreeController
        : null;
    if (live != null && live.layers.hidesTasks && data.tasks.isNotEmpty) {
      return Center(
        child: LinearSurfaceButton(
          label: '当前没有可见任务 · 恢复图层',
          onTap: live.layers.reset,
        ),
      );
    }
    if (live != null && live.filter != PlanningFilter.all) {
      return Center(
        child: LinearSurfaceButton(
          label: '未找到匹配任务 · 清除筛选',
          onTap: () => live.setFilter(PlanningFilter.all),
        ),
      );
    }
    if (live != null &&
        live.timeLanes &&
        live.onlyMonth &&
        data.tasks.isNotEmpty) {
      return Center(
        child: LinearSurfaceButton(
          label: '该月暂无安排 · 查看全部任务',
          onTap: () => live.setTimeScope(onlyMonth: false),
        ),
      );
    }
    if (live != null && live.tasksOnly) {
      return Center(
        child: LinearSurfaceButton(
          label: '新建任务',
          icon: Icons.add,
          isPrimary: true,
          touchTarget: true,
          onTap: () => createWorkspaceTask(context, live),
        ),
      );
    }
    if (!data.isLocal) return const Center(child: Text('备份中没有存活任务'));
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final caption = data.canRestore
        ? '从一件临时任务或一个长期目标开始。如需恢复旧备份，请在新建前导入。'
        : '先建一项独立任务，或创建长期目标后逐步拆解。';
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(t.space4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 384),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_tree_outlined,
                size: 32,
                color: t.accentPrimary,
              ),
              SizedBox(height: t.space4),
              Text(
                live != null
                    ? '开始规划'
                    : controller.synchronized
                    ? '同步演练'
                    : '本机规划',
                style: style.titleMedium,
              ),
              SizedBox(height: t.space2),
              Text(
                caption,
                textAlign: TextAlign.center,
                style: style.bodyMedium?.copyWith(color: t.textSecondary),
              ),
              SizedBox(height: t.space4),
              Wrap(
                spacing: t.space2,
                runSpacing: t.space2,
                alignment: WrapAlignment.center,
                children: [
                  LinearSurfaceButton(
                    label: '新建任务',
                    icon: Icons.add,
                    isPrimary: true,
                    onTap: () => openPlanningEditor(context, controller),
                  ),
                  LinearSurfaceButton(
                    label: '新建长期目标',
                    icon: Icons.flag_outlined,
                    onTap: () =>
                        openPlanningEditor(context, controller, goal: true),
                  ),
                ],
              ),
              SizedBox(height: t.space3),
              LinearSurfaceButton(
                label: live != null
                    ? '在设置中恢复备份'
                    : controller.synchronized
                    ? '导出备份'
                    : data.canRestore
                    ? '打开备份或样例'
                    : '切换数据',
                compact: true,
                onTap: live?.openSettings ?? onSource,
              ),
              SizedBox(height: t.space3),
              Text(
                live != null
                    ? '如需导入备份，请在空库中新建任务前恢复。'
                    : controller.synchronized
                    ? '两端使用独立演练库，联网后交换修改。'
                    : '自动保存在本机，两端各自独立。',
                style: style.bodySmall?.copyWith(color: t.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
