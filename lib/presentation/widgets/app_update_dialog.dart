import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_update_models.dart';
import '../providers/app_update_provider.dart';
import 'linear_surface_button.dart';

part 'app_update_controls.dart';

/// Displays the Crisp Light update modal with Update Now / Remind Later / Skip
/// actions and live download + SHA-256 verification progress.
Future<void> showAppUpdateDialog(BuildContext context) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (BuildContext _) => const AppUpdateDialog(),
);

class AppUpdateDialog extends ConsumerWidget {
  const AppUpdateDialog({super.key});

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

    final badge = Container(
      padding: EdgeInsets.symmetric(horizontal: tokens.space2, vertical: 3),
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
    );
    final version = Text(
      'PlanTree v${state.currentVersion} → v${release.version}',
      style: AppTheme.tabular(textTheme.titleLarge!),
      overflow: isAndroid ? null : TextOverflow.ellipsis,
    );
    final close = LinearSurfaceButton(
      key: const ValueKey<String>('update_dialog_close'),
      icon: Icons.close,
      compact: true,
      tooltip: '稍后提醒',
      touchTarget: isAndroid,
      onTap: () {
        unawaited(notifier.snoozeCurrentRelease());
        Navigator.of(context).pop();
      },
    );
    final releaseLink = LinearSurfaceButton(
      key: const ValueKey<String>('update_dialog_open_web'),
      icon: Icons.open_in_new,
      label: '发布页',
      compact: true,
      touchTarget: isAndroid,
      onTap: () => unawaited(notifier.openReleasePage()),
    );
    final hint = Text(
      subtitle,
      style: AppTheme.tabular(
        textTheme.labelSmall!.copyWith(color: tokens.textSecondary),
      ),
    );
    return Dialog(
      key: const ValueKey<String>('app_update_dialog'),
      elevation: 0,
      backgroundColor: tokens.bgSurface,
      insetPadding: isAndroid
          ? EdgeInsets.all(tokens.space4)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 468),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  badge,
                  SizedBox(width: tokens.space2),
                  if (isAndroid) const Spacer() else Expanded(child: version),
                  if (!isDownloading && !isReady) close,
                ],
              ),
              SizedBox(height: tokens.space2),
              if (isAndroid) ...[
                version,
                SizedBox(height: tokens.space1),
                hint,
                SizedBox(height: tokens.space2),
                Align(alignment: Alignment.centerLeft, child: releaseLink),
              ] else
                Row(
                  children: [
                    Expanded(child: hint),
                    SizedBox(width: tokens.space2),
                    releaseLink,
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
                _UpdateProgress(state),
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
              _UpdateActions(
                state: state,
                notifier: notifier,
                downloading: isDownloading,
                ready: isReady,
                development: isDev,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
