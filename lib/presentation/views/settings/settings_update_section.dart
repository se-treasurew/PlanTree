import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_update_models.dart';
import '../../providers/app_update_provider.dart';
import '../../widgets/app_update_dialog.dart';
import '../../widgets/linear_surface_button.dart';
import 'settings_section_card.dart';

/// Fourth Settings group ("关于与更新") controlling automatic startup checks,
/// manual check trigger, update launch, and skipped-version management.
class SettingsUpdateSection extends ConsumerWidget {
  const SettingsUpdateSection({super.key});

  String _modeLabel(AppInstallMode mode) {
    return switch (mode) {
      AppInstallMode.installed => '安装版',
      AppInstallMode.portable => '便携版',
      AppInstallMode.android => 'Android',
      AppInstallMode.development => '开发构建',
    };
  }

  String _formatLastChecked(int? timestampMs) {
    if (timestampMs == null) return '尚未检查';
    final DateTime dt = DateTime.fromMillisecondsSinceEpoch(
      timestampMs,
      isUtc: true,
    ).toLocal();
    final String hh = dt.hour.toString().padLeft(2, '0');
    final String mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.month}/${dt.day} $hh:$mm';
  }

  String _buildStatusLine(AppUpdateState state) {
    final String lastChecked = _formatLastChecked(state.prefs.lastCheckedAtMs);
    final bool androidAssetMissing =
        state.installMode == AppInstallMode.android &&
        state.hasNewerRelease &&
        state.latestRelease?.androidAsset == null;
    final String availableStatus = state.hasNewerRelease
        ? '发现新版本 v${state.latestRelease!.version}${androidAssetMissing ? '，但未提供 Android APK' : ''} · 上次检查：$lastChecked'
        : '上次检查：$lastChecked';
    return switch (state.stage) {
      AppUpdateStage.checking => '正在连接 GitHub Releases 检查更新…',
      AppUpdateStage.downloading =>
        '正在后台下载新版本 v${state.latestRelease?.version ?? ''}…',
      AppUpdateStage.verifying => '正在校验更新包完整性 (SHA-256)…',
      AppUpdateStage.readyToInstall =>
        state.installMode == AppInstallMode.android
            ? '校验通过，正在打开 Android 系统安装器…'
            : '校验通过，正在准备重启并安装更新…',
      AppUpdateStage.error => state.errorMessage ?? '检查更新失败，请稍后重试',
      AppUpdateStage.available when state.hasNewerRelease => availableStatus,
      AppUpdateStage.upToDate => '当前已是最新版本 · 上次检查：$lastChecked',
      AppUpdateStage.idle => availableStatus,
      _ => '上次检查：$lastChecked',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppUpdateState state = ref.watch(appUpdateProvider);
    final AppUpdateNotifier notifier = ref.read(appUpdateProvider.notifier);
    final bool android = state.installMode == AppInstallMode.android;
    final bool touchTargets = android || SettingsLayout.isTouch(context);
    final bool canInstallUpdate =
        state.hasNewerRelease &&
        (!android || state.latestRelease?.androidAsset != null);
    final String? skipped = state.prefs.skippedVersion;

    return SettingsGroup(
      title: '关于与更新',
      children: <Widget>[
        SettingsToggleRow(
          key: const ValueKey<String>('setting_toggle_auto_update'),
          label: '自动检测新版本',
          description:
              '启动时在后台连接 GitHub Releases 检查更新，发现新版本时主动提醒（仅拉取版本号，不上传任何本地数据）',
          value: state.prefs.autoCheckEnabled,
          onChanged: (bool next) =>
              unawaited(notifier.setAutoCheckEnabled(next)),
        ),
        SettingsActionRow(
          label:
              'PlanTree v${state.currentVersion} · ${_modeLabel(state.installMode)}',
          description: _buildStatusLine(state),
          accentDescription:
              canInstallUpdate && state.stage != AppUpdateStage.error,
          trailing: Wrap(
            spacing: tokens.space2,
            runSpacing: tokens.space2,
            children: <Widget>[
              LinearSurfaceButton(
                key: const ValueKey<String>('settings_check_update_button'),
                icon: Icons.refresh_rounded,
                label: state.stage == AppUpdateStage.checking ? '检查中…' : '检查更新',
                touchTarget: touchTargets,
                onTap: state.isBusy
                    ? null
                    : () => unawaited(notifier.checkForUpdatesManually()),
              ),
              if (canInstallUpdate)
                LinearSurfaceButton(
                  key: const ValueKey<String>(
                    'settings_open_update_dialog_button',
                  ),
                  icon: Icons.system_update_alt_rounded,
                  label: '更新至 v${state.latestRelease!.version}',
                  isPrimary: true,
                  touchTarget: touchTargets,
                  onTap: () => unawaited(showAppUpdateDialog(context)),
                ),
              LinearSurfaceButton(
                key: const ValueKey<String>('settings_open_releases_button'),
                icon: Icons.open_in_new,
                label: '发布页',
                touchTarget: touchTargets,
                onTap: () => unawaited(notifier.openReleasePage()),
              ),
            ],
          ),
          footer: skipped == null
              ? null
              : Container(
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
                      Expanded(
                        child: Text(
                          '已跳过 v$skipped 的自动更新提醒（仍可随时手动更新）',
                          style: AppTheme.tabular(
                            textTheme.labelSmall!.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: tokens.space2),
                      LinearSurfaceButton(
                        key: const ValueKey<String>(
                          'settings_clear_skipped_version',
                        ),
                        label: '恢复提醒',
                        compact: true,
                        touchTarget: touchTargets,
                        onTap: () => unawaited(notifier.clearSkippedVersion()),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
