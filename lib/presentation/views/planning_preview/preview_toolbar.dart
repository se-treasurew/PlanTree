import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../widgets/linear_surface_button.dart';
import 'preview_controller.dart';
import 'preview_controls.dart';

class PreviewToolbar extends StatelessWidget {
  const PreviewToolbar({
    super.key,
    required this.controller,
    required this.onSource,
    required this.onAdd,
    required this.onDetails,
    required this.wide,
  });
  final PreviewController controller;
  final VoidCallback onSource;
  final VoidCallback onAdd;
  final VoidCallback onDetails;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final c = controller;
    final text = Theme.of(context).textTheme;
    final touch =
        MediaQuery.sizeOf(context).width < 760 ||
        Theme.of(context).platform == TargetPlatform.android;
    final writable = !c.data.readOnly;
    final local = c.data.isLocal;
    final source = c.sourceName;
    final action = c.synchronized ? '导出备份' : '切换数据';
    final compact = MediaQuery.sizeOf(context).width < 620;
    final short = MediaQuery.sizeOf(context).height < 480;
    final barHeight = short
        ? 44.0
        : touch
        ? 52.0
        : 56.0;
    return ColoredBox(
      color: t.bgSurface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: barHeight,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? t.space2 : t.space4,
              ),
              child: Row(
                children: [
                  if (!compact) ...[
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: t.accentPrimary,
                        borderRadius: BorderRadius.circular(t.radiusMd),
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(t.space2),
                        child: Icon(
                          Icons.account_tree_outlined,
                          size: 18,
                          color: t.bgSurface,
                        ),
                      ),
                    ),
                    SizedBox(width: t.space2),
                    Text('PlanTree', style: text.titleMedium),
                    SizedBox(width: t.space2),
                    Text(
                      'V3',
                      style: text.labelSmall?.copyWith(
                        color: t.accentPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: t.space6),
                  ],
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final side in TreePerspective.values)
                              Padding(
                                padding: EdgeInsets.only(right: t.space1),
                                child: LinearSurfaceButton(
                                  label: side == TreePerspective.goal
                                      ? '按目标'
                                      : '按时间',
                                  icon: side == TreePerspective.goal
                                      ? Icons.account_tree_outlined
                                      : Icons.calendar_today_outlined,
                                  isActive: side == c.perspective,
                                  compact: compact,
                                  touchTarget: touch,
                                  onTap: () => c.switchPerspective(side),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (wide) ...[
                    Text(
                      local
                          ? c.synchronized
                                ? '演练数据'
                                : '仅保存在本机'
                          : writable
                          ? '演示日期  ${Granularity.day.periodKeyForDate(c.data.today)}'
                          : '备份只读',
                      style: AppTheme.tabular(
                        text.bodySmall!.copyWith(color: t.textSecondary),
                      ),
                    ),
                    SizedBox(width: t.space3),
                  ],
                  LinearSurfaceButton(
                    icon: c.synchronized
                        ? Icons.download_outlined
                        : writable
                        ? Icons.folder_open
                        : Icons.dataset_outlined,
                    label: wide ? action : null,
                    tooltip: action,
                    compact: true,
                    touchTarget: touch,
                    onTap: onSource,
                  ),
                  if (writable) ...[
                    SizedBox(width: t.space2),
                    LinearSurfaceButton(
                      label: !compact ? '新建' : null,
                      tooltip: local ? '新建任务或长期目标' : '新建样例',
                      icon: Icons.add,
                      compact: compact,
                      touchTarget: touch,
                      isPrimary: true,
                      onTap: onAdd,
                    ),
                  ],
                ],
              ),
            ),
          ),
          Divider(height: t.borderWidth, color: t.borderSubtle),
          SizedBox(
            height: touch ? barHeight : 48,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? t.space1 : t.space4,
              ),
              child: Row(
                children: [
                  if (c.byTime)
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!wide && c.repository != null)
                                Padding(
                                  padding: EdgeInsets.only(left: t.space2),
                                  child: Text(
                                    source,
                                    style: text.bodySmall?.copyWith(
                                      color: t.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              PreviewMonth(controller: c),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(left: compact ? t.space2 : 0),
                        child: Text(
                          '$source · ${c.data.tasks.length} 项任务',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.tabular(
                            text.bodySmall!.copyWith(
                              color: t.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (c.byTime && c.data.history.isNotEmpty) ...[
                    LinearSurfaceButton(
                      icon: Icons.history,
                      label: wide ? '历史安排' : null,
                      touchTarget: touch,
                      tooltip: c.showHistory ? '隐藏历史安排' : '显示历史安排',
                      compact: true,
                      isActive: c.showHistory,
                      onTap: c.toggleHistory,
                    ),
                    SizedBox(width: t.space1),
                  ],
                  LinearSurfaceButton(
                    icon: c.graph
                        ? Icons.format_list_bulleted
                        : Icons.account_tree_outlined,
                    label: !compact ? (c.graph ? '列表' : '树形图') : null,
                    tooltip: c.graph ? '切换到列表' : '切换到树形图',
                    compact: true,
                    touchTarget: touch,
                    onTap: c.toggleMode,
                  ),
                  SizedBox(width: t.space1),
                  LinearSurfaceButton(
                    icon: Icons.tune,
                    tooltip: '节点详情',
                    onTap: onDetails,
                    compact: true,
                    touchTarget: touch,
                  ),
                ],
              ),
            ),
          ),
          Divider(height: t.borderWidth, color: t.borderSubtle),
        ],
      ),
    );
  }
}
