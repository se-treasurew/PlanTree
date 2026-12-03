import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_version.dart';
import '../../core/platform/app_update_gateway.dart';
import '../../core/platform/app_update_prefs_store.dart';
import '../../domain/models/app_update_models.dart';
import '../../domain/services/app_update_service.dart';
import 'repository_providers.dart';
import 'shell_navigation_provider.dart';

/// Current semantic version overrideable in tests.
final Provider<String> appCurrentVersionProvider = Provider<String>(
  (Ref _) => AppVersion.current,
);

/// Persistence store for update preferences; overridden in `main.dart` with
/// [FileAppUpdatePrefsStore] on Windows.
final Provider<AppUpdatePrefsStore> appUpdatePrefsStoreProvider =
    Provider<AppUpdatePrefsStore>((Ref _) => InMemoryAppUpdatePrefsStore());

/// Preloaded initial update preferences injected in `main.dart`.
final Provider<AppUpdatePrefs> appUpdatePrefsInitialProvider =
    Provider<AppUpdatePrefs>((Ref _) => const AppUpdatePrefs());

/// Platform update gateway; overridden in `main.dart` with
/// [WindowsAppUpdateGateway] on Windows.
final Provider<AppUpdateGateway> appUpdateGatewayProvider =
    Provider<AppUpdateGateway>((Ref _) => const NoopAppUpdateGateway());

/// Pure-Dart update policy & parser service.
final Provider<AppUpdateService> appUpdateServiceProvider =
    Provider<AppUpdateService>((Ref _) => const AppUpdateService());

/// Delay before running the deferred background check after first frame.
final Provider<Duration> appUpdateAutoCheckDelayProvider = Provider<Duration>(
  (Ref _) => const Duration(seconds: 3),
);

/// Controls automatic startup update checks, manual checks, snooze/skip
/// persistence, verified downloads, and clean Windows update handoff.
class AppUpdateNotifier extends Notifier<AppUpdateState> {
  bool _checkInFlight = false;
  bool _downloadCancelled = false;

  @override
  AppUpdateState build() {
    final String currentVersion = ref.watch(appCurrentVersionProvider);
    final AppUpdatePrefs initialPrefs = ref.watch(
      appUpdatePrefsInitialProvider,
    );
    final AppInstallMode installMode = ref
        .watch(appUpdateGatewayProvider)
        .detectInstallMode();
    return AppUpdateState(
      currentVersion: currentVersion,
      installMode: installMode,
      prefs: initialPrefs,
    );
  }

  Future<void> _persistPrefs(AppUpdatePrefs next) async {
    state = state.copyWith(prefs: next);
    await ref.read(appUpdatePrefsStoreProvider).save(next);
  }

  /// Toggles background automatic update checking on startup.
  Future<void> setAutoCheckEnabled(bool enabled) async {
    await _persistPrefs(state.prefs.copyWith(autoCheckEnabled: enabled));
  }

  /// Snoozes automatic update prompts for 24 hours.
  Future<void> snoozeCurrentRelease() async {
    final DateTime now = ref.read(localClockProvider)();
    final int untilMs = now
        .toUtc()
        .add(AppUpdateService.defaultSnoozeDuration)
        .millisecondsSinceEpoch;
    state = state.copyWith(pendingAutoPrompt: false);
    await _persistPrefs(state.prefs.copyWith(snoozedUntilMs: untilMs));
  }

  /// Marks the currently discovered release as skipped so automatic prompts
  /// ignore it until a strictly newer release is published.
  Future<void> skipCurrentRelease() async {
    final AppReleaseInfo? release = state.latestRelease;
    state = state.copyWith(pendingAutoPrompt: false);
    if (release == null) return;
    await _persistPrefs(
      state.prefs.copyWith(
        skippedVersion: release.version,
        snoozedUntilMs: null,
      ),
    );
  }

  /// Clears any previously skipped version so the user can be reminded again.
  Future<void> clearSkippedVersion() async {
    await _persistPrefs(state.prefs.copyWith(skippedVersion: null));
  }

  void consumeAutoPrompt() {
    if (state.pendingAutoPrompt) {
      state = state.copyWith(pendingAutoPrompt: false);
    }
  }

  /// Runs a silent background check if auto-checking is enabled and the 12h
  /// throttle interval has elapsed. Never surfaces errors to the user.
  Future<void> runStartupAutoCheckIfDue() async {
    if (_checkInFlight || state.isBusy) return;
    final AppUpdateService service = ref.read(appUpdateServiceProvider);
    final DateTime now = ref.read(localClockProvider)();
    if (!service.shouldRunAutoCheck(prefs: state.prefs, now: now)) {
      return;
    }
    _checkInFlight = true;
    try {
      final AppReleaseInfo? release = await ref
          .read(appUpdateGatewayProvider)
          .fetchLatestRelease();
      if (!ref.mounted) return;
      final AppUpdatePrefs updatedPrefs = state.prefs.copyWith(
        lastCheckedAtMs: now.toUtc().millisecondsSinceEpoch,
      );
      await ref.read(appUpdatePrefsStoreProvider).save(updatedPrefs);
      if (!ref.mounted) return;
      if (release == null ||
          !service.isUpdateAvailable(state.currentVersion, release)) {
        state = state.copyWith(
          prefs: updatedPrefs,
          latestRelease: release,
          stage: AppUpdateStage.upToDate,
          errorMessage: null,
        );
        return;
      }
      final bool shouldPrompt =
          service.shouldShowAutoPrompt(
            prefs: updatedPrefs,
            currentVersion: state.currentVersion,
            release: release,
            now: now,
          ) &&
          (state.installMode != AppInstallMode.android ||
              release.androidAsset != null);
      state = state.copyWith(
        prefs: updatedPrefs,
        latestRelease: release,
        stage: AppUpdateStage.available,
        errorMessage: null,
        pendingAutoPrompt: shouldPrompt,
      );
    } catch (_) {
      // Silent by design during automatic background checks.
    } finally {
      _checkInFlight = false;
    }
  }

  /// Explicitly triggered from Settings. Ignores throttle, snooze, and skip.
  Future<void> checkForUpdatesManually() async {
    if (_checkInFlight || state.isBusy) return;
    _checkInFlight = true;
    final AppUpdateService service = ref.read(appUpdateServiceProvider);
    final DateTime now = ref.read(localClockProvider)();
    state = state.copyWith(
      stage: AppUpdateStage.checking,
      errorMessage: null,
      pendingAutoPrompt: false,
    );
    try {
      final AppReleaseInfo? release = await ref
          .read(appUpdateGatewayProvider)
          .fetchLatestRelease();
      if (!ref.mounted) return;
      final AppUpdatePrefs updatedPrefs = state.prefs.copyWith(
        lastCheckedAtMs: now.toUtc().millisecondsSinceEpoch,
      );
      await ref.read(appUpdatePrefsStoreProvider).save(updatedPrefs);
      if (!ref.mounted) return;
      if (release == null ||
          !service.isUpdateAvailable(state.currentVersion, release)) {
        state = state.copyWith(
          prefs: updatedPrefs,
          latestRelease: release,
          stage: AppUpdateStage.upToDate,
          errorMessage: null,
        );
        return;
      }
      state = state.copyWith(
        prefs: updatedPrefs,
        latestRelease: release,
        stage: AppUpdateStage.available,
        errorMessage: null,
      );
    } on AppUpdateException catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        stage: AppUpdateStage.error,
        errorMessage: error.message,
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        stage: AppUpdateStage.error,
        errorMessage: '检查更新失败：$error',
      );
    } finally {
      _checkInFlight = false;
    }
  }

  /// Downloads, verifies SHA-256, spawns the detached Windows upgrade script,
  /// and cleanly exits PlanTree so the upgrade can proceed without locks.
  Future<void> startUpdateAndRestart() async {
    final AppReleaseInfo? release = state.latestRelease;
    if (release == null || state.isBusy) return;
    final AppUpdateGateway gateway = ref.read(appUpdateGatewayProvider);

    if (state.installMode == AppInstallMode.development) {
      await openReleasePage();
      return;
    }

    final AppUpdateService service = ref.read(appUpdateServiceProvider);
    final ReleaseAssetInfo? asset = service.selectAssetForMode(
      release,
      state.installMode,
    );
    final ReleaseAssetInfo? checksumAsset = release.checksumAsset;
    if (asset == null || checksumAsset == null) {
      final String message = state.installMode == AppInstallMode.android
          ? '当前发布版本缺少 Android APK 或 SHA256SUMS.txt，请前往 GitHub 发布页查看。'
          : '当前版本缺少对应的安装包或 SHA256SUMS.txt 校验文件，请前往 GitHub 手动下载。';
      state = state.copyWith(
        stage: AppUpdateStage.error,
        errorMessage: message,
      );
      return;
    }

    _downloadCancelled = false;
    state = state.copyWith(
      stage: AppUpdateStage.downloading,
      downloadReceivedBytes: 0,
      downloadTotalBytes: asset.sizeBytes,
      errorMessage: null,
      pendingAutoPrompt: false,
    );

    try {
      final Map<String, String> checksums = await gateway.fetchSha256Sums(
        checksumAsset,
      );
      if (!ref.mounted) return;
      final String? expectedSha = checksums[asset.name];
      if (expectedSha == null || expectedSha.isEmpty) {
        throw AppUpdateException(
          '校验清单中未找到 ${asset.name} 的 SHA-256 摘要，已取消自动更新。',
        );
      }

      final String downloadedPath = await gateway.downloadAndVerifyAsset(
        asset: asset,
        targetVersion: release.version,
        expectedSha256: expectedSha,
        onProgress: (int received, int total) {
          if (!ref.mounted) return;
          final bool finishedBytes = total > 0 && received >= total;
          state = state.copyWith(
            stage: finishedBytes
                ? AppUpdateStage.verifying
                : AppUpdateStage.downloading,
            downloadReceivedBytes: received,
            downloadTotalBytes: total,
          );
        },
        isCancelled: () => _downloadCancelled,
      );
      if (!ref.mounted) return;

      state = state.copyWith(stage: AppUpdateStage.readyToInstall);
      await gateway.launchUpdateHandoff(
        mode: state.installMode,
        downloadedFilePath: downloadedPath,
        targetVersion: release.version,
      );
      if (!ref.mounted) return;
      if (state.installMode == AppInstallMode.android) {
        state = state.copyWith(stage: AppUpdateStage.available);
        return;
      }
      await ref.read(desktopLifecycleServiceProvider).exitApplication();
    } on AppUpdateCancelledException {
      if (!ref.mounted) return;
      state = state.copyWith(
        stage: AppUpdateStage.available,
        downloadReceivedBytes: 0,
        errorMessage: null,
      );
    } on AppUpdateException catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        stage: AppUpdateStage.error,
        errorMessage: error.message,
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        stage: AppUpdateStage.error,
        errorMessage: '更新失败：$error',
      );
    }
  }

  void cancelDownload() {
    if (state.stage == AppUpdateStage.downloading ||
        state.stage == AppUpdateStage.verifying) {
      _downloadCancelled = true;
    }
  }

  Future<void> openReleasePage() async {
    final String targetUrl =
        (state.latestRelease?.releaseUrl ?? '').trim().isNotEmpty
        ? state.latestRelease!.releaseUrl
        : AppVersion.releasesPageUrl;
    await ref.read(appUpdateGatewayProvider).openExternalUrl(targetUrl);
  }
}

final NotifierProvider<AppUpdateNotifier, AppUpdateState> appUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateState>(AppUpdateNotifier.new);
