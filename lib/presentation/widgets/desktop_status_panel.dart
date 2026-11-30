import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_lifecycle_service.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../views/settings/settings_section_card.dart';
import '../views/settings/settings_segmented_control.dart';

/// Unified "桌面与后台" settings group containing window-close behavior
/// configuration and optional Windows silent autostart toggle.
class DesktopStatusPanel extends StatelessWidget {
  const DesktopStatusPanel({
    super.key,
    required this.lifecycle,
    required this.windowCloseBehavior,
    required this.onWindowCloseBehaviorChanged,
    this.desktopNoteEnabled,
    this.onDesktopNoteEnabledChanged,
    this.launchAtStartupEnabled,
    this.launchAtStartupSupported = false,
    this.onLaunchAtStartupChanged,
  });

  final DesktopLifecycleService lifecycle;
  final WindowCloseBehavior windowCloseBehavior;
  final ValueChanged<WindowCloseBehavior> onWindowCloseBehaviorChanged;
  final bool? desktopNoteEnabled;
  final ValueChanged<bool>? onDesktopNoteEnabledChanged;
  final bool? launchAtStartupEnabled;
  final bool launchAtStartupSupported;
  final ValueChanged<bool>? onLaunchAtStartupChanged;

  static const List<SettingsSegmentOption<WindowCloseBehavior>> _closeOptions =
      <SettingsSegmentOption<WindowCloseBehavior>>[
    SettingsSegmentOption<WindowCloseBehavior>(
      key: ValueKey<String>('setting_close_ask'),
      value: WindowCloseBehavior.ask,
      label: '每次询问',
    ),
    SettingsSegmentOption<WindowCloseBehavior>(
      key: ValueKey<String>('setting_close_hideToTray'),
      value: WindowCloseBehavior.hideToTray,
      label: '最小化到托盘',
    ),
    SettingsSegmentOption<WindowCloseBehavior>(
      key: ValueKey<String>('setting_close_exit'),
      value: WindowCloseBehavior.exit,
      label: '直接退出',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool showTrayWarning = lifecycle.isDesktopSupported &&
        !lifecycle.isTrayActive &&
        windowCloseBehavior != WindowCloseBehavior.exit;

    final List<Widget> rows = <Widget>[
      if (lifecycle.isDesktopSupported)
        SettingsActionRow(
          label: '关闭窗口时',
          description: '点击右上角关闭按钮的默认行为，也可在弹窗中勾选“后续不再询问”',
          trailing: SettingsSegmentedControl<WindowCloseBehavior>(
            key: const ValueKey<String>('setting_window_close_behavior'),
            semanticLabel: '关闭窗口时',
            value: windowCloseBehavior,
            options: _closeOptions,
            onChanged: onWindowCloseBehaviorChanged,
          ),
          footer: showTrayWarning
              ? Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.space3,
                    vertical: tokens.space2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.bgCanvas,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    border: Border.all(
                      color: tokens.borderSubtle,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.info_outline,
                        size: 14,
                        color: tokens.textSecondary,
                      ),
                      SizedBox(width: tokens.space2),
                      Expanded(
                        child: Text(
                          '托盘不可用时，关闭窗口可选择退出或取消。',
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : null,
        ),
      if (lifecycle.isDesktopSupported && desktopNoteEnabled != null)
        SettingsToggleRow(
          key: const ValueKey<String>('setting_toggle_desktop_note'),
          label: '桌面当日便笺',
          description: '在桌面显示独立轻量便笺卡片（仅展示今日任务，支持固定桌面底层或悬浮置顶）',
          value: desktopNoteEnabled!,
          onChanged: onDesktopNoteEnabledChanged,
        ),
      if (launchAtStartupEnabled != null)
        SettingsToggleRow(
          key: const ValueKey<String>('setting_toggle_launch_at_startup'),
          label: '开机静默自启',
          description: '登录 Windows 时以 --minimized 静默驻留托盘并守护 30 秒后台提醒',
          value: launchAtStartupEnabled!,
          disabled: !launchAtStartupSupported,
          disabledHint: '仅 Windows 桌面端支持开机静默自启',
          onChanged:
              launchAtStartupSupported ? onLaunchAtStartupChanged : null,
        ),
    ];

    if (rows.isEmpty) {
      rows.add(
        SettingsActionRow(
          label: '桌面运行状态',
          description: '当前运行在非桌面环境，系统托盘与窗口关闭拦截已自动关闭',
          trailing: Text(
            '非桌面环境',
            style: textTheme.labelSmall?.copyWith(color: tokens.textSecondary),
          ),
        ),
      );
    }

    return SettingsGroup(title: '桌面与后台', children: rows);
  }
}
