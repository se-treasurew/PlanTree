import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/models/app_update_models.dart';
import 'app_update_gateway.dart';
import 'app_update_http_gateway.dart';

/// Android gateway that hands a verified APK to the system package installer.
class AndroidAppUpdateGateway implements AppUpdateGateway {
  AndroidAppUpdateGateway({
    AppUpdateHttpGateway? httpGateway,
    Future<Directory> Function()? cacheDirectoryProvider,
    MethodChannel? channel,
  }) : _http = httpGateway ?? const AppUpdateHttpGateway(),
       _cacheDirectoryProvider =
           cacheDirectoryProvider ?? getApplicationCacheDirectory,
       _channel = channel ?? const MethodChannel('com.plantree.app/app_update');

  final AppUpdateHttpGateway _http;
  final Future<Directory> Function() _cacheDirectoryProvider;
  final MethodChannel _channel;

  Future<Directory> _updateTempRoot() async {
    final Directory cache = await _cacheDirectoryProvider();
    return Directory('${cache.path}${Platform.pathSeparator}updates');
  }

  @override
  AppInstallMode detectInstallMode() => AppInstallMode.android;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 12),
  }) => _http.fetchLatestRelease(timeout: timeout);

  @override
  Future<Map<String, String>> fetchSha256Sums(
    ReleaseAssetInfo asset, {
    Duration timeout = const Duration(seconds: 12),
  }) => _http.fetchSha256Sums(asset, timeout: timeout);

  @override
  Future<String> downloadAndVerifyAsset({
    required ReleaseAssetInfo asset,
    required String targetVersion,
    required String expectedSha256,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) async => _http.downloadAndVerifyAsset(
    updateTempRoot: await _updateTempRoot(),
    asset: asset,
    targetVersion: targetVersion,
    expectedSha256: expectedSha256,
    onProgress: onProgress,
    isCancelled: isCancelled,
  );

  @override
  Future<void> launchUpdateHandoff({
    required AppInstallMode mode,
    required String downloadedFilePath,
    required String targetVersion,
  }) async {
    if (mode != AppInstallMode.android) {
      throw const AppUpdateException('Android 更新只能交接 APK 安装包。');
    }
    final File artifact = File(downloadedFilePath);
    if (!await artifact.exists() ||
        !artifact.path.toLowerCase().endsWith('.apk')) {
      throw const AppUpdateException('找不到已下载的 APK 更新文件，请重新下载。');
    }
    final Directory updateRoot = await _updateTempRoot();
    final String rootPath = await updateRoot.resolveSymbolicLinks();
    final String artifactPath = await artifact.resolveSymbolicLinks();
    if (!artifactPath.startsWith('$rootPath${Platform.pathSeparator}')) {
      throw const AppUpdateException('更新文件不在应用更新缓存目录中，已终止安装。');
    }
    try {
      await _channel.invokeMethod<void>('installApk', <String, String>{
        'path': artifactPath,
      });
    } on PlatformException catch (error) {
      throw AppUpdateException(error.message ?? '无法启动 Android 系统安装器。');
    }
  }

  @override
  Future<void> openExternalUrl(String url) async {
    if (!_http.isTrustedExternalUrl(url)) return;
    try {
      await _channel.invokeMethod<void>('openExternalUrl', <String, String>{
        'url': url.trim(),
      });
    } on PlatformException catch (error) {
      throw AppUpdateException(error.message ?? '无法打开 GitHub 发布页。');
    }
  }

  @override
  Future<void> cleanupStaleTempFiles() async =>
      _http.cleanupStaleTempFiles(await _updateTempRoot());
}
