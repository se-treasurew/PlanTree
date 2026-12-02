import 'package:material_ui/material_ui.dart';

import '../../../domain/models/app_settings.dart';
import '../../../domain/models/granularity.dart';
import '../../providers/workspace_providers.dart';
import 'settings_section_card.dart';
import 'settings_threshold_row.dart';

class SettingsCalendarSection extends StatelessWidget {
  const SettingsCalendarSection({
    super.key,
    required this.settings,
    required this.controller,
    required this.onOperation,
    required this.desktop,
  });

  final AppSettings settings;
  final SettingsActionsController controller;
  final Future<void> Function(Future<void> Function()) onOperation;
  final bool desktop;

  static const List<({Granularity g, String label, String desc})> _viewOptions =
      <({Granularity g, String label, String desc})>[
        (g: Granularity.day, label: '日视图', desc: '左侧上层参考、中间清单与近期逾期'),
        (g: Granularity.week, label: '周视图', desc: '本周目标与周一至周日 7 列日历看板'),
        (g: Granularity.month, label: '月视图', desc: '本月目标与经典 7 列月历网格'),
        (g: Granularity.year, label: '年视图', desc: '年度目标与 4×3 十二个月卡片'),
      ];

  static const Map<Granularity, String> _mobileDescriptions =
      <Granularity, String>{
        Granularity.day: '当日任务、排期与近期逾期',
        Granularity.week: '本周目标与每日任务摘要',
        Granularity.month: '本月目标与每日任务摘要',
        Granularity.year: '年度目标与各月任务摘要',
      };

  @override
  Widget build(BuildContext context) {
    return SettingsGroup(
      title: '视图与日历',
      children: <Widget>[
        for (final item in _viewOptions)
          SettingsToggleRow(
            key: ValueKey<String>('setting_toggle_${item.g.name}'),
            label: item.label,
            description: desktop ? item.desc : _mobileDescriptions[item.g]!,
            value: settings.isGranularityVisible(item.g),
            disabled:
                settings.isGranularityVisible(item.g) &&
                !settings.canDisableView(item.g),
            disabledHint: '至少保留一个时间尺度视图开启',
            onChanged:
                (settings.isGranularityVisible(item.g) &&
                    !settings.canDisableView(item.g))
                ? null
                : (bool next) => onOperation(
                    () => controller.setViewEnabled(item.g, next),
                  ),
          ),
        SettingsToggleRow(
          key: const ValueKey<String>('setting_toggle_day_timeline'),
          label: desktop ? '日视图右侧时间轴' : '分组显示已排期任务',
          description: settings.dayViewEnabled
              ? (desktop ? '在日视图右侧显示 00:00–24:00 拖拽排期时间轴' : '在日视图按排期时间分组显示任务')
              : '日视图已隐藏，开启日视图后生效',
          value: settings.dayTimelineEnabled,
          onChanged: (bool next) =>
              onOperation(() => controller.setDayTimelineEnabled(next)),
        ),
        if (desktop) ...<Widget>[
          SettingsToggleRow(
            key: const ValueKey<String>('setting_toggle_timeline_zoom_pan'),
            label: '时间轴滚轮缩放与右键拖拽',
            description: '在主面板与便笺时间轴中启用滚轮缩放刻度、右键拖拽平移及一键复位',
            value: settings.timelineZoomPanEnabled,
            onChanged: (bool next) =>
                onOperation(() => controller.setTimelineZoomPanEnabled(next)),
          ),
          SettingsThresholdRow(
            key: const ValueKey<String>('setting_timeline_drag_lock_threshold'),
            valuePercent: settings.timelineDragLockThresholdPercent,
            disabled: !settings.timelineZoomPanEnabled,
            onCommitted: (int percent) => onOperation(
              () => controller.setTimelineDragLockThresholdPercent(percent),
            ),
          ),
        ],
      ],
    );
  }
}
