import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/desktop_lifecycle_service.dart';
import '../../../core/platform/startup_launch_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_settings.dart';
import '../../providers/account_sync_providers.dart';
import '../../providers/planning_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/shell_navigation_provider.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/desktop_status_panel.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/task_action_dialogs.dart';
import 'account_planning_section.dart';
import 'account_sync_section.dart';
import 'settings_calendar_section.dart';
import 'settings_section_card.dart';
import 'settings_update_section.dart';

/// Settings for the calendar, active account, desktop, backup, and updates.
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({
    super.key,
    this.showDesktopSections = true,
    this.platformSettings,
  });

  final bool showDesktopSections;
  final Widget? platformSettings;

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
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
  Widget build(BuildContext context) => SettingsLayout(
    touch: !widget.showDesktopSections,
    child: _settingsBody(context),
  );

  Widget _settingsBody(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final inset = widget.showDesktopSections ? tokens.space6 : tokens.space4;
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
            padding: EdgeInsets.symmetric(horizontal: inset),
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
              padding: EdgeInsets.all(inset),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (ref.watch(accountSyncControllerProvider) !=
                          null) ...<Widget>[
                        AccountSyncSection(
                          exportBackup: () async =>
                              !(await controller.exportJsonBackup()).cancelled,
                        ),
                        if (ref.watch(planningAccountProvider) != null)
                          AccountPlanningSection(
                            exportBackup: () async =>
                                !(await controller.exportJsonBackup())
                                    .cancelled,
                          ),
                        SizedBox(height: tokens.space6),
                      ],
                      SettingsCalendarSection(
                        settings: settings,
                        controller: controller,
                        onOperation: _runSettingOp,
                        desktop: widget.showDesktopSections,
                      ),
                      if (widget.platformSettings
                          case final Widget panel) ...<Widget>[
                        SizedBox(height: tokens.space6),
                        panel,
                      ],
                      if (widget.showDesktopSections) ...<Widget>[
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
                          launchAtStartupEnabled:
                              settings.launchAtStartupEnabled,
                          launchAtStartupSupported: startupService.isSupported,
                          onLaunchAtStartupChanged: (bool next) =>
                              _runSettingOp(
                                () =>
                                    controller.setLaunchAtStartupEnabled(next),
                              ),
                        ),
                      ],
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

  Widget _buildBackupGroup(
    AppTokens tokens,
    SettingsActionsController controller,
  ) {
    final planning = ref.watch(planningRepositoryProvider) != null;
    final online = ref.watch(accountSyncStateProvider).value?.account != null;
    return SettingsGroup(
      title: '本地备份与恢复',
      children: <Widget>[
        SettingsActionRow(
          label: 'JSON 任务备份',
          description: planning
              ? '导出任务、长期目标、计划历史与软删除记录。仅可在空白离线库恢复新版或旧版 JSON。'
              : '导出全部任务与软删除记录（v1），恢复仅限空任务库并支持异常回滚',
          trailing: Wrap(
            spacing: tokens.space2,
            runSpacing: tokens.space2,
            children: <Widget>[
              LinearSurfaceButton(
                key: const ValueKey<String>('settings_export_json_button'),
                icon: Icons.upload_file_outlined,
                label: _backupBusy ? '处理中...' : '导出备份',
                isPrimary: true,
                touchTarget: !widget.showDesktopSections,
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
                touchTarget: !widget.showDesktopSections,
                onTap: _backupBusy || online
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
