import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/services/planning_filter_service.dart';
import '../../mobile/mobile_goal_tree_orientation.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_picker_dialog.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';
import 'preview_controls.dart';
import 'workspace_time_drop_bar.dart';
import 'workspace_tools.dart';
import 'workspace_view_tabs.dart';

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
    final moveHint = c.layout.active && !filtered;
    final stacked = mobile && moveHint && bounds.maxWidth < 480;
    final summary = [
      if (moveHint && !mobile) c.byTime ? '自由布局 · 拖动仅调整本机位置' : '拖卡片移动 · 拖连接点改挂',
      if (filtered) c.filter.label,
      if (c.filter == PlanningFilter.deferred)
        Granularity.day.periodKeyForDate(c.anchor),
      '${c.matches.length} 项任务',
      if (moveHint && mobile) c.byTime ? '长按移动' : '长按移动 · 拖线改挂',
    ].join(stacked ? '\n' : ' · ');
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
    Widget count = Text(
      summary,
      maxLines: stacked ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.tabular(
        Theme.of(context).textTheme.bodySmall!
            .copyWith(color: filtered ? t.accentPrimary : t.textSecondary),
      ),
    );
    if (stacked) {
      count = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: count,
      );
    }
    final editing = c.editor.multi;
    final tools = WorkspaceTools(controller: c, wide: wide, touch: touch);
    if (singleRow && editing) return WorkspaceMultiBar(controller: c);
    // Reserve the same space for tabs before and after the first undoable
    // change. Shrinking all three inside a FittedBox can make taps unreliable.
    final splitTools =
        mobile &&
        (bounds.maxWidth < 480 ||
            (singleRow && c.byTime && bounds.maxWidth < 880));
    final month = <Widget>[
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
    ];
    final controls = <Widget>[
      if (c.byTime && !splitTools) ...month else Expanded(child: count),
      if (splitTools) tools,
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
    final toolbar = ColoredBox(
      color: t.bgSurface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row([
            Expanded(
              flex: singleRow && !c.byTime ? 4 : 1,
              child: WorkspaceViewTabs(
                selected: c.perspective,
                compact: small || mobile,
                touch: touch,
                onSelect: (view) =>
                    view == null ? c.openClassic() : c.switchPerspective(view),
              ),
            ),
            if (singleRow) ...(splitTools ? month : controls),
            if (!splitTools) tools,
            if (mobile)
              const MobileGoalTreeOrientationButton(showGraphOptions: false),
            button(
              Icons.add,
              '新建任务或长期目标',
              onAdd,
              text: small ? null : '新建',
              primary: true,
            ),
          ]),
          if (!singleRow && splitTools && c.byTime && !editing) row(month),
          if (!singleRow || splitTools) ...[
            Divider(height: t.borderWidth, color: t.borderSubtle),
            if (editing) WorkspaceMultiBar(controller: c) else row(controls),
          ],
          if (c.byTime && !wide && !splitTools && filtered) count,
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
    return WorkspaceTimeDropBar(controller: c, child: toolbar);
  }
}
