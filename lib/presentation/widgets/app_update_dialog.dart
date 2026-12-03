import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_update_models.dart';
import '../providers/app_update_provider.dart';
import 'linear_surface_button.dart';

/// Displays the Crisp Light update modal with Update Now / Remind Later / Skip
/// actions and live download + SHA-256 verification progress.
Future<void> showAppUpdateDialog(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (BuildContext _) => const AppUpdateDialog(),
);

class AppUpdateDialog extends ConsumerWidget {
  const AppUpdateDialog({super.key});

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _modeHint(AppInstallMode mode) => switch (mode) {
    AppInstallMode.installed => '安装版将自动校验并静默覆盖升级，保留全部本地数据',
    AppInstallMode.portable => '便携版将自动校验压缩包并覆盖当前目录后重启',
    AppInstallMode.android => 'APK 校验通过后交由 Android 系统安装器确认覆盖安装',
    AppInstallMode.development => '当前为本地开发构建，点击下方按钮前往发布页查看',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppUpdateState state = ref.watch(appUpdateProvider);
    final AppUpdateNotifier notifier = ref.read(appUpdateProvider.notifier);
    final AppReleaseInfo? release = state.latestRelease;
    if (release == null) return const SizedBox.shrink();

    final bool isDownloading =
        state.stage == AppUpdateStage.downloading ||
        state.stage == AppUpdateStage.verifying;
    final bool isReady = state.stage == AppUpdateStage.readyToInstall;
    final bool isDev = state.installMode == AppInstallMode.development;
    final bool isAndroid = state.installMode == AppInstallMode.android;
    final DateTime? pub = release.publishedAt;
    final String subtitle = pub == null
        ? _modeHint(state.installMode)
        : '${pub.year}-${pub.month.toString().padLeft(2, '0')}-${pub.day.toString().padLeft(2, '0')} · ${_modeHint(state.installMode)}';

    return Dialog(
      key: const ValueKey<String>('app_update_dialog'),
      elevation: 0,
      backgroundColor: tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 468),
        child: Padding(
          padding: EdgeInsets.all(tokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.space2,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.bgSelected,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    ),
                    child: Text(
                      '新版本可用',
                      style: textTheme.labelSmall?.copyWith(
                        color: tokens.accentPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(width: tokens.space2),
                  Expanded(
                    child: Text(
                      'PlanTree v${state.currentVersion} → v${release.version}',
                      style: AppTheme.tabular(textTheme.titleLarge!),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (!isDownloading && !isReady)
                    LinearSurfaceButton(
                      key: const ValueKey<String>('update_dialog_close'),
                      icon: Icons.close,
                      compact: true,
                      tooltip: '稍后提醒',
                      touchTarget: isAndroid,
                      onTap: () {
                        unawaited(notifier.snoozeCurrentRelease());
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
              SizedBox(height: tokens.space2),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      subtitle,
                      style: AppTheme.tabular(
                        textTheme.labelSmall!.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: tokens.space2),
                  LinearSurfaceButton(
                    key: const ValueKey<String>('update_dialog_open_web'),
                    icon: Icons.open_in_new,
                    label: '发布页',
                    compact: true,
                    touchTarget: isAndroid,
                    onTap: () => unawaited(notifier.openReleasePage()),
                  ),
                ],
              ),
              SizedBox(height: tokens.space3),
              Container(
                constraints: const BoxConstraints(maxHeight: 196),
                padding: EdgeInsets.all(tokens.space3),
                decoration: BoxDecoration(
                  color: tokens.bgCanvas,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(
                    color: tokens.borderSubtle,
                    width: tokens.borderWidth,
                  ),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    release.notes.isEmpty ? '本次更新包含体验优化与问题修复。' : release.notes,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.textPrimary,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
              if (isDownloading || isReady) ...<Widget>[
                SizedBox(height: tokens.space3),
                _buildProgress(tokens, textTheme, state),
              ],
              if (state.stage == AppUpdateStage.error &&
                  state.errorMessage != null) ...<Widget>[
                SizedBox(height: tokens.space3),
                Container(
                  padding: EdgeInsets.all(tokens.space3),
                  decoration: BoxDecoration(
                    color: tokens.semanticOverdueBg,
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                    border: Border.all(
                      color: tokens.semanticOverdue,
                      width: tokens.borderWidth,
                    ),
                  ),
                  child: Text(
                    state.errorMessage!,
                    style: textTheme.labelSmall?.copyWith(
                      color: tokens.semanticOverdue,
                    ),
                  ),
                ),
              ],
              SizedBox(height: tokens.space4),
              _buildFooter(
                context,
                tokens,
                state,
                notifier,
                isDownloading,
                isReady,
                isDev,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgress(
    AppTokens tokens,
    TextTheme textTheme,
    AppUpdateState state,
  ) {
    final double progress =
        state.stage == AppUpdateStage.verifying ||
            state.stage == AppUpdateStage.readyToInstall
        ? 1.0
        : (state.downloadProgress ?? 0.0);
    final int percent = (progress * 100).round();
    final String status = switch (state.stage) {
      AppUpdateStage.verifying => '正在校验文件完整性 (SHA-256)…',
      AppUpdateStage.readyToInstall => '校验通过，准备应用更新…',
      _ =>
        state.downloadTotalBytes > 0
            ? '正在下载更新… $percent% (${_formatBytes(state.downloadReceivedBytes)} / ${_formatBytes(state.downloadTotalBytes)})'
            : '正在下载更新… ${_formatBytes(state.downloadReceivedBytes)}',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          status,
          style: AppTheme.tabular(
            textTheme.labelSmall!.copyWith(color: tokens.textSecondary),
          ),
        ),
        SizedBox(height: tokens.space2),
        Container(
          height: 5,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: tokens.bgHover,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
          ),
          child: FractionallySizedBox(
            widthFactor: progress.clamp(0.02, 1.0),
            child: Container(
              decoration: BoxDecoration(
                color: tokens.accentPrimary,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter(
    BuildContext context,
    AppTokens tokens,
    AppUpdateState state,
    AppUpdateNotifier notifier,
    bool isDownloading,
    bool isReady,
    bool isDev,
  ) {
    if (isReady) {
      return Align(
        alignment: Alignment.centerRight,
        child: Text(
          state.installMode == AppInstallMode.android
              ? '校验通过，正在打开系统安装器…'
              : '校验通过，正在退出并启动升级程序…',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: tokens.accentPrimary),
        ),
      );
    }
    if (isDownloading) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          LinearSurfaceButton(
            key: const ValueKey<String>('update_dialog_cancel_download'),
            label: '取消下载',
            touchTarget: state.installMode == AppInstallMode.android,
            onTap: notifier.cancelDownload,
          ),
        ],
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: tokens.space2,
      runSpacing: tokens.space2,
      children: <Widget>[
        LinearSurfaceButton(
          key: const ValueKey<String>('update_dialog_skip'),
          label: '跳过此版本',
          touchTarget: state.installMode == AppInstallMode.android,
          onTap: () {
            unawaited(notifier.skipCurrentRelease());
            Navigator.of(context).pop();
          },
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            LinearSurfaceButton(
              key: const ValueKey<String>('update_dialog_snooze'),
              label: '稍后提醒',
              touchTarget: state.installMode == AppInstallMode.android,
              onTap: () {
                unawaited(notifier.snoozeCurrentRelease());
                Navigator.of(context).pop();
              },
            ),
            SizedBox(width: tokens.space2),
            LinearSurfaceButton(
              key: const ValueKey<String>('update_dialog_install'),
              icon: isDev ? Icons.open_in_new : Icons.system_update_alt_rounded,
              label: isDev
                  ? '前往下载页'
                  : (state.stage == AppUpdateStage.error ? '重试更新' : '立即更新'),
              isPrimary: true,
              touchTarget: state.installMode == AppInstallMode.android,
              onTap: () => unawaited(notifier.startUpdateAndRestart()),
            ),
          ],
        ),
      ],
    );
  }
}
