import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/desktop_lifecycle_service.dart';
import '../../../core/platform/startup_launch_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_settings.dart';
import '../../../domain/models/granularity.dart';
import '../../providers/repository_providers.dart';
import '../../providers/shell_navigation_provider.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/desktop_status_panel.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/task_action_dialogs.dart';
import 'settings_section_card.dart';

/// Application settings workspace: 4 independent view visibility switches
/// (minimum 1 kept enabled), Day Timeline toggle, local JSON backup/restore via
/// `file_selector`, and Windows desktop status.
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  static const List<({Granularity g, String label, String desc})> _viewOptions =
      <({Granularity g, String label, String desc})>[
    (g: Granularity.day, label: '日视图', desc: '左侧上层参考、中间清单与近期逾期、右侧可选时间轴'),
    (g: Granularity.week, label: '周视图', desc: '顶部本周目标 + 周一至周日 7 列日历分栏看板'),
    (g: Granularity.month, label: '月视图', desc: '顶部本月目标 + 经典 7 列月历网格'),
    (g: Granularity.year, label: '年视图', desc: '顶部年度目标 + 4×3 十二个月卡片总览'),
  ];

  bool _backupBusy = false;

  Future<void> _runSettingOp(Future<void> Function() op) async {
    try {
      await op();
    } catch (error) {
      if (mounted) {
        showTaskActionFeedback(context, describeActionError(error), isError: true);
      }
    }
  }

  Future<void> _runBackupOp(
    Future<BackupOperationResult> Function() op,
    String Function(int count) successMessage,
  ) async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final BackupOperationResult result = await op();
      if (mounted && !result.cancelled) {
        showTaskActionFeedback(context, successMessage(result.taskCount));
      }
    } catch (error) {
      if (mounted) {
        showTaskActionFeedback(context, describeActionError(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final DesktopLifecycleService lifecycle =
        ref.watch(desktopLifecycleServiceProvider);
    final StartupLaunchService startupService =
        ref.watch(startupLaunchServiceProvider);
    final SettingsActionsController controller =
        ref.read(settingsActionsProvider);

    return ColoredBox(
      color: tokens.bgCanvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            height: 52,
            padding: EdgeInsets.symmetric(horizontal: tokens.space6),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              border: Border(
                bottom: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
            ),
            child: Text(
              '设置',
              key: const ValueKey<String>('workspace_title'),
              style: textTheme.titleLarge,
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(tokens.space6),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildViewSwitchesCard(tokens, settings, controller),
                      SizedBox(height: tokens.space4),
                      _buildBackupCard(tokens, controller),
                      SizedBox(height: tokens.space4),
                      SettingsSectionCard(
                        title: 'Windows 开机自启与后台提醒',
                        description:
                            '开启自启后将以 --minimized 静默驻留托盘（零闪窗、不抢占焦点）；后台每 30 秒串行检查日任务提醒，支持跨午夜提前提醒与系统休眠恢复补发。',
                        child: SettingsToggleRow(
                          key: const ValueKey<String>(
                            'setting_toggle_launch_at_startup',
                          ),
                          label: '开机静默自启',
                          description:
                              '登录 Windows 时自动静默启动至系统托盘并开启后台任务提醒',
                          value: settings.launchAtStartupEnabled,
                          disabled: !startupService.isSupported,
                          disabledHint: '仅 Windows 桌面端支持开机静默自启',
                          onChanged: startupService.isSupported
                              ? (bool next) => _runSettingOp(
                                    () => controller
                                        .setLaunchAtStartupEnabled(next),
                                  )
                              : null,
                        ),
                      ),
                      SizedBox(height: tokens.space4),
                      DesktopStatusPanel(lifecycle: lifecycle),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewSwitchesCard(
    AppTokens tokens,
    AppSettings settings,
    SettingsActionsController controller,
  ) {
    return SettingsSectionCard(
      title: '时间尺度视图开关',
      description: '四个时间尺度视图均可独立开关，至少保留一个开启；隐藏视图不删除任务且复盘树仍可见。',
      child: Column(
        children: <Widget>[
          for (final item in _viewOptions)
            SettingsToggleRow(
              key: ValueKey<String>('setting_toggle_${item.g.name}'),
              label: item.label,
              description: item.desc,
              value: settings.isGranularityVisible(item.g),
              disabled: settings.isGranularityVisible(item.g) &&
                  !settings.canDisableView(item.g),
              disabledHint: '至少保留一个时间尺度视图开启',
              onChanged: (settings.isGranularityVisible(item.g) &&
                      !settings.canDisableView(item.g))
                  ? null
                  : (bool next) => _runSettingOp(
                        () => controller.setViewEnabled(item.g, next),
                      ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.space2),
            child: Divider(
              height: tokens.borderWidth,
              thickness: tokens.borderWidth,
              color: tokens.borderSubtle,
            ),
          ),
          SettingsToggleRow(
            key: const ValueKey<String>('setting_toggle_day_timeline'),
            label: '日视图右侧时间轴',
            description: settings.dayViewEnabled
                ? '开启后在日视图右侧显示 00:00–24:00 拖拽时间轴'
                : '日视图已隐藏，开启日视图后生效',
            value: settings.dayTimelineEnabled,
            onChanged: (bool next) =>
                _runSettingOp(() => controller.setDayTimelineEnabled(next)),
          ),
        ],
      ),
    );
  }

  Widget _buildBackupCard(
    AppTokens tokens,
    SettingsActionsController controller,
  ) {
    return SettingsSectionCard(
      title: '本地 JSON 备份与恢复',
      description:
          '导出包含全部任务业务字段与软删除记录（format_version: 1），不含通知去重记录与设置。恢复仅限空任务库，校验失败自动整批回滚。',
      child: Wrap(
        spacing: tokens.space2,
        runSpacing: tokens.space2,
        children: <Widget>[
          LinearSurfaceButton(
            key: const ValueKey<String>('settings_export_json_button'),
            icon: Icons.upload_file_outlined,
            label: _backupBusy ? '处理中...' : '导出 JSON 备份',
            isPrimary: true,
            onTap: _backupBusy
                ? null
                : () => _runBackupOp(
                      controller.exportJsonBackup,
                      (int count) => '已导出 JSON 备份（共 $count 条记录）',
                    ),
          ),
          LinearSurfaceButton(
            key: const ValueKey<String>('settings_restore_json_button'),
            icon: Icons.download_outlined,
            label: '从 JSON 恢复（仅限空库）',
            onTap: _backupBusy
                ? null
                : () => _runBackupOp(
                      controller.restoreJsonBackup,
                      (int count) => '已从 JSON 备份恢复 $count 条记录',
                    ),
          ),
        ],
      ),
    );
  }
}
