import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_lifecycle_service.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../views/settings/settings_section_card.dart';
import '../views/settings/settings_segmented_control.dart';
import 'instant_context_menu.dart';
import 'linear_surface_button.dart';

enum _DesktopAction { hideToTray, exit }

/// Unified "桌面与后台" settings group displaying live tray/startup status,
/// quick tray/exit actions (0ms instant menu), window-close behavior selector,
/// and optional Windows silent autostart toggle.
class DesktopStatusPanel extends StatelessWidget {
  const DesktopStatusPanel({
    super.key,
    required this.lifecycle,
    required this.windowCloseBehavior,
    required this.onWindowCloseBehaviorChanged,
    this.launchAtStartupEnabled,
    this.launchAtStartupSupported = false,
    this.onLaunchAtStartupChanged,
  });

  final DesktopLifecycleService lifecycle;
  final WindowCloseBehavior windowCloseBehavior;
  final ValueChanged<WindowCloseBehavior> onWindowCloseBehaviorChanged;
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
          description: '点击右上角关闭按钮的默认行为，也可在弹窗中勾选“记住选择”',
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
                      Icon(Icons.info_outline, size: 14, color: tokens.textSecondary),
                      SizedBox(width: tokens.space2),
                      Expanded(
                        child: Text(
                          '托盘不可用时，关闭窗口可选择退出或取消。',
                          style: textTheme.labelSmall?.copyWith(color: tokens.textSecondary),
                        ),
                      ),
                    ],
                  ),
                )
              : null,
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
          trailing: _StatusBadge(lifecycle: lifecycle),
        ),
      );
    }

    return SettingsGroup(
      title: '桌面与后台',
      trailing: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: tokens.space2,
        runSpacing: tokens.space1,
        children: <Widget>[
          _StatusBadge(lifecycle: lifecycle),
          if (lifecycle.isDesktopSupported)
            _DesktopQuickActionsButton(lifecycle: lifecycle),
        ],
      ),
      children: rows,
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.lifecycle});

  final DesktopLifecycleService lifecycle;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool ready = lifecycle.isTrayActive;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: ready ? tokens.semanticDone : tokens.textMuted,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(
                    text: ready ? '托盘已就绪' : '托盘不可用',
                    style: textTheme.labelSmall?.copyWith(
                      color: ready ? tokens.semanticDone : tokens.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  TextSpan(
                    text: lifecycle.launchedMinimized ? ' · 静默启动' : ' · 常规启动',
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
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

class _DesktopQuickActionsButton extends StatelessWidget {
  const _DesktopQuickActionsButton({required this.lifecycle});

  final DesktopLifecycleService lifecycle;

  Future<void> _openMenu(BuildContext context) async {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    final Offset anchor = box == null
        ? Offset.zero
        : box.localToGlobal(Offset(box.size.width, box.size.height + 4));
    final _DesktopAction? selected = await showInstantContextMenu<_DesktopAction>(
      context: context,
      globalPosition: anchor,
      entries: <InstantMenuEntry<_DesktopAction>>[
        if (lifecycle.isTrayActive)
          const InstantMenuActionItem<_DesktopAction>(
            value: _DesktopAction.hideToTray,
            icon: Icons.visibility_off_outlined,
            label: '隐藏至托盘',
          ),
        const InstantMenuActionItem<_DesktopAction>(
          value: _DesktopAction.exit,
          icon: Icons.power_settings_new,
          label: '安全退出',
          isDanger: true,
        ),
      ],
    );
    if (selected == _DesktopAction.hideToTray) {
      unawaited(lifecycle.hideToTray());
    } else if (selected == _DesktopAction.exit) {
      unawaited(lifecycle.exitApplication());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (BuildContext buttonContext) => LinearSurfaceButton(
        key: const ValueKey<String>('desktop_actions_menu'),
        icon: Icons.more_horiz,
        compact: true,
        tooltip: '更多桌面操作',
        onTap: () => unawaited(_openMenu(buttonContext)),
      ),
    );
  }
}
