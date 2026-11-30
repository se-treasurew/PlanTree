import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/desktop_lifecycle_service.dart';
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
    if (_backupBusy) {
      return;
    }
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
      if (mounted) {
        setState(() => _backupBusy = false);
      }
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
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              border: Border(
                bottom: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '设置',
                key: const ValueKey<String>('workspace_title'),
                style: textTheme.titleLarge,
              ),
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
                      DesktopStatusPanel(lifecycle: lifecycle),
                      SizedBox(height: tokens.space2),
                      Text(
                        '提示：Windows 开机静默自启（--minimized）与后台系统通知提醒将在 Slice 6 接入。',
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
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
      description:
          '四个时间尺度视图均可独立开启或隐藏，至少保留一个处于开启状态。隐藏视图不会删除任何任务，关联复盘树中仍可见。',
      child: Column(
        children: <Widget>[
          for (final item in _viewOptions) ...<Widget>[
            Builder(
              builder: (BuildContext _) {
                final bool enabled = settings.isGranularityVisible(item.g);
                final bool lockedLast =
                    enabled && !settings.canDisableView(item.g);
                return SettingsToggleRow(
                  key: ValueKey<String>('setting_toggle_${item.g.name}'),
                  label: item.label,
                  description: item.desc,
                  value: enabled,
                  disabled: lockedLast,
                  disabledHint: '至少保留一个时间尺度视图开启',
                  onChanged: lockedLast
                      ? null
                      : (bool next) => _runSettingOp(
                            () => controller.setViewEnabled(item.g, next),
                          ),
                );
              },
            ),
          ],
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
