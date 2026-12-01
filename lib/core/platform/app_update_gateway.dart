import '../../domain/models/app_update_models.dart';

/// User-facing recoverable update error (network, rate limit, or hash mismatch).
class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Thrown when the user cancels an active update download.
class AppUpdateCancelledException implements Exception {
  const AppUpdateCancelledException();
}

/// Platform boundary for fetching GitHub Release metadata, streaming verified
/// downloads, and handing off in-place Windows upgrades.
abstract class AppUpdateGateway {
  AppInstallMode detectInstallMode();

  Future<AppReleaseInfo?> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 12),
  });

  Future<Map<String, String>> fetchSha256Sums(
    ReleaseAssetInfo asset, {
    Duration timeout = const Duration(seconds: 12),
  });

  Future<String> downloadAndVerifyAsset({
    required ReleaseAssetInfo asset,
    required String targetVersion,
    required String expectedSha256,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  });

  Future<void> launchUpdateHandoff({
    required AppInstallMode mode,
    required String downloadedFilePath,
    required String targetVersion,
  });

  Future<void> openExternalUrl(String url);

  Future<void> cleanupStaleTempFiles();
}

/// Safe fallback gateway for tests and non-Windows environments.
class NoopAppUpdateGateway implements AppUpdateGateway {
  const NoopAppUpdateGateway({this.mode = AppInstallMode.development});

  final AppInstallMode mode;

  @override
  AppInstallMode detectInstallMode() => mode;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 12),
  }) async =>
      null;

  @override
  Future<Map<String, String>> fetchSha256Sums(
    ReleaseAssetInfo asset, {
    Duration timeout = const Duration(seconds: 12),
  }) async =>
      const <String, String>{};

  @override
  Future<String> downloadAndVerifyAsset({
    required ReleaseAssetInfo asset,
    required String targetVersion,
    required String expectedSha256,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    throw const AppUpdateException('当前环境不支持自动下载更新。');
  }

  @override
  Future<void> launchUpdateHandoff({
    required AppInstallMode mode,
    required String downloadedFilePath,
    required String targetVersion,
  }) async {}

  @override
  Future<void> openExternalUrl(String url) async {}

  @override
  Future<void> cleanupStaleTempFiles() async {}
}
