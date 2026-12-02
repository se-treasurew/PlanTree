import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/desktop_lifecycle_service.dart';
import '../../../core/platform/startup_launch_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_settings.dart';
import '../../../domain/models/granularity.dart';
import '../../providers/account_sync_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/shell_navigation_provider.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/desktop_status_panel.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/task_action_dialogs.dart';
import 'account_sync_section.dart';
import 'settings_section_card.dart';
import 'settings_threshold_row.dart';
import 'settings_update_section.dart';

/// Settings for the calendar, active account, desktop, backup, and updates.
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  static const List<({Granularity g, String label, String desc})> _viewOptions =
      <({Granularity g, String label, String desc})>[
        (g: Granularity.day, label: '日视图', desc: '左侧上层参考、中间清单与近期逾期'),
        (g: Granularity.week, label: '周视图', desc: '本周目标与周一至周日 7 列日历看板'),
        (g: Granularity.month, label: '月视图', desc: '本月目标与经典 7 列月历网格'),
        (g: Granularity.year, label: '年视图', desc: '年度目标与 4×3 十二个月卡片'),
      ];

  bool _backupBusy = false;

  Future<void> _runSettingOp(Future<void> Function() op) async {
    try {
      await op();
    } catch (error) {
      if (mounted) {
        showTaskActionFeedback(
          context,
          describeActionError(error),
          isError: true,
        );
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
        showTaskActionFeedback(
          context,
          describeActionError(error),
          isError: true,
        );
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
    final DesktopLifecycleService lifecycle = ref.watch(
      desktopLifecycleServiceProvider,
    );
    final StartupLaunchService startupService = ref.watch(
      startupLaunchServiceProvider,
    );
    final SettingsActionsController controller = ref.read(
      settingsActionsProvider,
    );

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
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildViewsGroup(settings, controller),
                      if (ref.watch(accountSyncControllerProvider) !=
                          null) ...<Widget>[
                        SizedBox(height: tokens.space6),
                        AccountSyncSection(
                          exportBackup: () async =>
                              !(await controller.exportJsonBackup()).cancelled,
                        ),
                      ],
                      SizedBox(height: tokens.space6),
                      DesktopStatusPanel(
                        lifecycle: lifecycle,
                        windowCloseBehavior: settings.windowCloseBehavior,
                        onWindowCloseBehaviorChanged:
                            (WindowCloseBehavior next) => _runSettingOp(
                              () => controller.setWindowCloseBehavior(next),
                            ),
                        desktopNoteEnabled: settings.desktopNoteEnabled,
                        onDesktopNoteEnabledChanged: (bool next) =>
                            _runSettingOp(
                              () => controller.setDesktopNoteEnabled(next),
                            ),
                        launchAtStartupEnabled: settings.launchAtStartupEnabled,
                        launchAtStartupSupported: startupService.isSupported,
                        onLaunchAtStartupChanged: (bool next) => _runSettingOp(
                          () => controller.setLaunchAtStartupEnabled(next),
                        ),
                      ),
                      SizedBox(height: tokens.space6),
                      _buildBackupGroup(tokens, controller),
                      SizedBox(height: tokens.space6),
                      const SettingsUpdateSection(),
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

  Widget _buildViewsGroup(
    AppSettings settings,
    SettingsActionsController controller,
  ) {
    return SettingsGroup(
      title: '视图与日历',
      children: <Widget>[
        for (final item in _viewOptions)
          SettingsToggleRow(
            key: ValueKey<String>('setting_toggle_${item.g.name}'),
            label: item.label,
            description: item.desc,
            value: settings.isGranularityVisible(item.g),
            disabled:
                settings.isGranularityVisible(item.g) &&
                !settings.canDisableView(item.g),
            disabledHint: '至少保留一个时间尺度视图开启',
            onChanged:
                (settings.isGranularityVisible(item.g) &&
                    !settings.canDisableView(item.g))
                ? null
                : (bool next) => _runSettingOp(
                    () => controller.setViewEnabled(item.g, next),
                  ),
          ),
        SettingsToggleRow(
          key: const ValueKey<String>('setting_toggle_day_timeline'),
          label: '日视图右侧时间轴',
          description: settings.dayViewEnabled
              ? '在日视图右侧显示 00:00–24:00 拖拽排期时间轴'
              : '日视图已隐藏，开启日视图后生效',
          value: settings.dayTimelineEnabled,
          onChanged: (bool next) =>
              _runSettingOp(() => controller.setDayTimelineEnabled(next)),
        ),
        SettingsToggleRow(
          key: const ValueKey<String>('setting_toggle_timeline_zoom_pan'),
          label: '时间轴滚轮缩放与右键拖拽',
          description: '在主面板与便笺时间轴中启用滚轮缩放刻度、右键拖拽平移及一键复位',
          value: settings.timelineZoomPanEnabled,
          onChanged: (bool next) =>
              _runSettingOp(() => controller.setTimelineZoomPanEnabled(next)),
        ),
        SettingsThresholdRow(
          key: const ValueKey<String>('setting_timeline_drag_lock_threshold'),
          valuePercent: settings.timelineDragLockThresholdPercent,
          disabled: !settings.timelineZoomPanEnabled,
          onCommitted: (int percent) => _runSettingOp(
            () => controller.setTimelineDragLockThresholdPercent(percent),
          ),
        ),
      ],
    );
  }

  Widget _buildBackupGroup(
    AppTokens tokens,
    SettingsActionsController controller,
  ) {
    return SettingsGroup(
      title: '本地备份与恢复',
      children: <Widget>[
        SettingsActionRow(
          label: 'JSON 任务备份',
          description: '导出全部任务与软删除记录（v1），恢复仅限空任务库并支持异常回滚',
          trailing: Wrap(
            spacing: tokens.space2,
            runSpacing: tokens.space2,
            children: <Widget>[
              LinearSurfaceButton(
                key: const ValueKey<String>('settings_export_json_button'),
                icon: Icons.upload_file_outlined,
                label: _backupBusy ? '处理中...' : '导出备份',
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
                label: '从 JSON 恢复',
                onTap: _backupBusy
                    ? null
                    : () => _runBackupOp(
                        controller.restoreJsonBackup,
                        (int count) => '已从 JSON 备份恢复 $count 条记录',
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
