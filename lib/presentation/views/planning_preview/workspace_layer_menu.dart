import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/canvas_layer.dart';
import '../../../domain/services/planning_filter_service.dart';
import '../../widgets/linear_action_target.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

class WorkspaceLayerButton extends StatelessWidget {
  const WorkspaceLayerButton({
    super.key,
    required this.controller,
    this.compact = false,
  });

  final WorkspaceTreeController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return LinearSurfaceButton(
      key: const ValueKey('canvas-layers'),
      tooltip: '显示图层',
      icon: Icons.layers_outlined,
      label: compact ? null : '图层',
      compact: true,
      touchTarget:
          compact || Theme.of(context).platform == TargetPlatform.android,
      isActive: c.layers.customized,
      onTap: () => showDialog<void>(
        context: context,
        builder: (dialog) => ListenableBuilder(
          listenable: c,
          builder: (_, _) => _Layers(controller: c),
        ),
      ),
    );
  }
}

class _Layers extends StatelessWidget {
  const _Layers({required this.controller});
  final WorkspaceTreeController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = context.tokens;
    final text = Theme.of(context).textTheme;
    final layers = c.layers;
    final filtered = c.filter != PlanningFilter.all;
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    Widget option(CanvasLayer layer, String label, {bool enabled = true}) {
      final shown = layers.shows(layer);
      final color = !enabled || !shown ? t.textSecondary : t.textPrimary;
      return Semantics(
        toggled: shown,
        enabled: enabled,
        child: LinearActionTarget(
          key: ValueKey('layer-${layer.name}'),
          onTap: enabled ? () => layers.toggle(layer) : null,
          child: Container(
            constraints: BoxConstraints(
              minHeight: mobile ? t.touchTargetMin : 36,
            ),
            padding: EdgeInsets.symmetric(vertical: t.space1),
            child: Row(
              spacing: t.space3,
              children: [
                Icon(
                  shown
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                  color: enabled && shown ? t.accentPrimary : t.textMuted,
                ),
                Expanded(
                  child: Text(
                    label,
                    style: text.bodyMedium!.copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget section(String title) => Padding(
      padding: EdgeInsets.only(top: t.space3, bottom: t.space1),
      child: Text(
        title,
        style: text.labelMedium!.copyWith(color: t.textSecondary),
      ),
    );

    return PlanningDialog(
      scroll: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              t.space4,
              t.space2,
              t.space2,
              t.space2,
            ),
            child: Row(
              spacing: t.space2,
              children: [
                Expanded(
                  child: Text(
                    c.byTime ? '按时间 · 图层' : '按目标 · 图层',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium,
                  ),
                ),
                LinearSurfaceButton(
                  key: const ValueKey('layers-reset'),
                  label: '恢复默认',
                  compact: true,
                  touchTarget: mobile,
                  onTap: layers.customized ? layers.reset : null,
                ),
                LinearSurfaceButton(
                  icon: Icons.close,
                  tooltip: '关闭图层',
                  compact: true,
                  touchTarget: mobile,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Divider(height: t.borderWidth, color: t.borderSubtle),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(t.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '仅在本次工作区会话生效。两张图分别记忆，隐藏任务时保留必要的上级路径。',
                    style: text.bodySmall!.copyWith(color: t.textSecondary),
                  ),
                  section('任务'),
                  option(CanvasLayer.independent, '独立任务及其分支'),
                  option(CanvasLayer.completed, '已完成任务'),
                  option(CanvasLayer.cancelled, '已取消任务'),
                  if (c.byTime && !c.tasksOnly)
                    option(
                      CanvasLayer.history,
                      filtered ? '历史安排 · 清除筛选后可用' : '历史安排',
                      enabled: !filtered,
                    ),
                  section('关系'),
                  option(CanvasLayer.links, '分支连线'),
                  option(CanvasLayer.crossPeriod, '跨期标识与连线'),
                  if (c.byTime && !c.tasksOnly)
                    option(
                      CanvasLayer.historyLinks,
                      '历史安排连线',
                      enabled:
                          !filtered &&
                          c.showHistory &&
                          layers.shows(CanvasLayer.links),
                    ),
                  section('卡片与画布'),
                  option(CanvasLayer.colors, c.tasksOnly ? '任务色标' : '任务与目标色标'),
                  option(CanvasLayer.notes, '放大时显示备注'),
                  if (c.timeLanes || !c.tasksOnly)
                    option(
                      CanvasLayer.guides,
                      c.timeLanes && !c.layout.active ? '分栏辅助线' : '吸附网格辅助点',
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
