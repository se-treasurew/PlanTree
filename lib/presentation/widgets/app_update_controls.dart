part of 'app_update_dialog.dart';

class _UpdateProgress extends StatelessWidget {
  const _UpdateProgress(this.state);
  final AppUpdateState state;

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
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
}

class _UpdateActions extends StatelessWidget {
  const _UpdateActions({
    required this.state,
    required this.notifier,
    required this.downloading,
    required this.ready,
    required this.development,
  });
  final AppUpdateState state;
  final AppUpdateNotifier notifier;
  final bool downloading, ready, development;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (ready) {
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
    if (downloading) {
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
        Wrap(
          spacing: tokens.space2,
          runSpacing: tokens.space2,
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
            LinearSurfaceButton(
              key: const ValueKey<String>('update_dialog_install'),
              icon: development
                  ? Icons.open_in_new
                  : Icons.system_update_alt_rounded,
              label: development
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
