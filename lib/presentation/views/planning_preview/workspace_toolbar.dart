import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/planning_filter_service.dart';
import '../../mobile/mobile_goal_tree_orientation.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';
import 'preview_controls.dart';

class WorkspaceToolbar extends StatelessWidget {
  const WorkspaceToolbar({
    super.key,
    required this.controller,
    required this.bounds,
    required this.onAdd,
    required this.onDetails,
    required this.wide,
  });

  final WorkspaceTreeController controller;
  final BoxConstraints bounds;
  final VoidCallback onAdd;
  final VoidCallback onDetails;
  final bool wide;

  Future<void> _filter(BuildContext context) async {
    final c = controller;
    final t = context.tokens;
    final choice = await showDialog<PlanningFilter>(
      context: context,
      builder: (dialog) => PlanningDialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('筛选当前任务', style: Theme.of(context).textTheme.titleMedium),
            SizedBox(height: t.space2),
            Text(
              '筛选时保留上级路径，隐藏历史安排。数量只统计匹配的任务。',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textSecondary),
            ),
            SizedBox(height: t.space3),
            for (final f in PlanningFilter.values)
              Padding(
                padding: EdgeInsets.only(bottom: t.space1),
                child: LinearSurfaceButton(
                  label: f == PlanningFilter.deferred
                      ? '本期顺延 · 选择参考日期'
                      : f.label,
                  isActive: c.filter == f,
                  touchTarget: true,
                  onTap: () => Navigator.pop(dialog, f),
                ),
              ),
          ],
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice != PlanningFilter.deferred) {
      c.setFilter(choice);
      return;
    }
    final day = await showTargetPeriodPickerDialog(
      context,
      granularity: Granularity.day,
      initialPeriodKey: Granularity.day.periodKeyForDate(c.anchor),
      today: c.data.today,
      title: '选择顺延任务所在的日、周、月、年',
    );
    if (day != null && context.mounted) {
      c.setFilter(
        choice,
        date: Granularity.day.tryParsePeriodRange(day)!.start,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final t = context.tokens;
    final mobile = Theme.of(context).platform == TargetPlatform.android;
    final singleRow =
        mobile && bounds.maxHeight < 480 && bounds.maxWidth >= 648;
    final small = singleRow || bounds.maxWidth < 640;
    final touch = small || mobile;
    final filtered = c.filter != PlanningFilter.all;
    final label = c.graph ? '列表' : '树形图';
    final summary = [
      if (filtered) c.filter.label,
      if (c.filter == PlanningFilter.deferred)
        Granularity.day.periodKeyForDate(c.anchor),
      '${c.matches.length} 项任务',
    ].join(' · ');
    Widget button(
      IconData icon,
      String tip,
      VoidCallback? action, {
      String? text,
      bool active = false,
      bool primary = false,
    }) => LinearSurfaceButton(
      label: text,
      tooltip: tip,
      icon: icon,
      onTap: action,
      isActive: active,
      isPrimary: primary,
      compact: true,
      touchTarget: touch,
    );
    Widget row(List<Widget> children) => Padding(
      padding: EdgeInsets.symmetric(
        horizontal: small ? t.space1 : t.space3,
        vertical: t.space1,
      ),
      child: Row(spacing: t.space1, children: children),
    );
    final count = Text(
      summary,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.tabular(
        Theme.of(context).textTheme.bodySmall!
            .copyWith(color: filtered ? t.accentPrimary : t.textSecondary),
      ),
    );
    final controls = <Widget>[
      if (c.byTime) ...[
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: PreviewMonth(controller: c),
            ),
          ),
        ),
        if (wide) count,
        if (!filtered)
          button(
            Icons.history,
            c.showHistory ? '隐藏历史安排' : '显示历史安排',
            c.toggleHistory,
            text: wide ? '历史安排' : null,
            active: c.showHistory,
          ),
      ] else
        Expanded(child: count),
      button(
        Icons.filter_list,
        '筛选任务',
        () => _filter(context),
        active: filtered,
        text: wide ? '筛选' : null,
      ),
      button(
        c.graph ? Icons.format_list_bulleted : Icons.account_tree_outlined,
        '切换到$label',
        c.toggleMode,
        text: wide ? label : null,
      ),
      button(Icons.tune, '节点详情', onDetails),
    ];
    return ColoredBox(
      color: t.bgSurface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row([
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: t.space1,
                    children: [
                      for (final view in TreePerspective.values)
                        LinearSurfaceButton(
                          label: view == TreePerspective.goal ? '按目标' : '按时间',
                          icon: small
                              ? null
                              : view == TreePerspective.goal
                              ? Icons.account_tree_outlined
                              : Icons.calendar_today_outlined,
                          isActive: c.perspective == view,
                          compact: true,
                          touchTarget: touch,
                          onTap: () => c.switchPerspective(view),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (singleRow) ...controls,
            if (mobile)
              const MobileGoalTreeOrientationButton(showGraphOptions: false),
            button(
              Icons.history_toggle_off,
              '切换到原树图',
              c.openClassic,
              text: wide ? '原树图' : null,
            ),
            button(
              Icons.add,
              '新建任务或长期目标',
              onAdd,
              text: small ? null : '新建',
              primary: true,
            ),
          ]),
          if (!singleRow) ...[
            Divider(height: t.borderWidth, color: t.borderSubtle),
            row(controls),
          ],
          if (c.byTime && !wide && filtered) count,
          if (c.selectionHidden || c.temporarilyShown)
            LinearSurfaceButton(
              label: c.temporarilyShown ? '临时显示中 · 恢复筛选' : '所选任务已隐藏 · 临时显示',
              compact: true,
              touchTarget: touch,
              onTap: c.toggleTemporary,
            ),
          if (c.loading)
            LinearProgressIndicator(minHeight: t.borderWidth)
          else if (c.historyError)
            TextButton(
              onPressed: c.retryHistory,
              child: const Text('历史安排读取失败，点击重试'),
            )
          else
            Divider(height: t.borderWidth, color: t.borderSubtle),
        ],
      ),
    );
  }
}
