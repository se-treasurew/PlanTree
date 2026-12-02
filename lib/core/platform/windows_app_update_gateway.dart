import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../domain/models/app_update_models.dart';
import '../../domain/services/app_update_service.dart';
import '../config/app_version.dart';
import '../utils/sha256_utils.dart';
import 'app_update_gateway.dart';

typedef HiddenUpdaterLauncher = Future<bool> Function({
  required String workingDirectory,
  required String scriptFileName,
});

/// Windows implementation of [AppUpdateGateway] using `dart:io` [HttpClient],
/// strict GitHub HTTPS host allowlisting, single-pass SHA-256 verification,
/// and detached PowerShell upgrade handoff.
class WindowsAppUpdateGateway implements AppUpdateGateway {
  WindowsAppUpdateGateway({
    this.updateService = const AppUpdateService(),
    String? resolvedExecutablePath,
    this.tempRootOverride,
    this.processIdOverride,
    this.hiddenUpdaterLauncher,
  }) : _resolvedExecutablePath =
            resolvedExecutablePath ?? Platform.resolvedExecutable;

  final AppUpdateService updateService;
  final String _resolvedExecutablePath;
  final Directory? tempRootOverride;
  final int? processIdOverride;
  final HiddenUpdaterLauncher? hiddenUpdaterLauncher;

  static const MethodChannel _windowHostChannel =
      MethodChannel('com.plantree.app/window_host');
  static const int _maxRedirects = 5;
  static const String _userAgent = 'PlanTree/${AppVersion.current}';

  Directory get _updateTempRoot =>
      tempRootOverride ??
      Directory('${Directory.systemTemp.path}${Platform.pathSeparator}PlanTreeUpdate');

  @override
  AppInstallMode detectInstallMode() {
    try {
      final File exeFile = File(_resolvedExecutablePath);
      final Directory exeDir = exeFile.parent;
      final File uninstaller =
          File('${exeDir.path}${Platform.pathSeparator}unins000.exe');
      if (uninstaller.existsSync()) {
        return AppInstallMode.installed;
      }
      Directory current = exeDir;
      for (int depth = 0; depth < 6; depth++) {
        final File pubspec =
            File('${current.path}${Platform.pathSeparator}pubspec.yaml');
        if (pubspec.existsSync()) {
          return AppInstallMode.development;
        }
        final Directory parent = current.parent;
        if (parent.path == current.path) break;
        current = parent;
      }
      return AppInstallMode.portable;
    } catch (_) {
      return AppInstallMode.development;
    }
  }

  @override
  Future<AppReleaseInfo?> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final HttpClient client = _createClient(timeout);
    try {
      final HttpClientResponse response = await _getWithAllowlistedRedirects(
        client: client,
        initialUri: AppVersion.latestReleaseApiUri,
        accept: 'application/vnd.github+json',
        timeout: timeout,
      );
      final String body = await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode == 404) {
        return null;
      }
      if (response.statusCode == 403 || response.statusCode == 429) {
        return await _fetchLatestReleaseViaWebRedirect(
          client: client,
          timeout: timeout,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppUpdateException('检查更新失败（HTTP ${response.statusCode}）。');
      }
      final Object? decoded = jsonDecode(body);
      if (decoded is! Map<Object?, Object?>) {
        throw const AppUpdateException('无法解析版本信息，请稍后再试。');
      }
      return updateService.parseGitHubReleaseJson(
        decoded.cast<String, Object?>(),
      );
    } on AppUpdateException {
      rethrow;
    } on TimeoutException {
      throw const AppUpdateException('连接 GitHub 超时，请检查网络或稍后再试。');
    } on SocketException {
      throw const AppUpdateException('无法连接网络，请检查网络连接后重试。');
    } catch (error) {
      throw AppUpdateException('检查更新失败：$error');
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<Map<String, String>> fetchSha256Sums(
    ReleaseAssetInfo asset, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final Uri? uri = Uri.tryParse(asset.downloadUrl);
    if (uri == null || !updateService.isAllowedDownloadUrl(uri)) {
      throw const AppUpdateException('校验文件地址不受信任，已终止更新。');
    }
    final HttpClient client = _createClient(timeout);
    try {
      final HttpClientResponse response = await _getWithAllowlistedRedirects(
        client: client,
        initialUri: uri,
        timeout: timeout,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppUpdateException('获取校验清单失败（HTTP ${response.statusCode}）。');
      }
      final String text = await response.transform(utf8.decoder).join().timeout(timeout);
      return updateService.parseSha256Sums(text);
    } on AppUpdateException {
      rethrow;
    } catch (_) {
      throw const AppUpdateException('获取 SHA-256 校验清单失败，请重试或前往发布页手动下载。');
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<String> downloadAndVerifyAsset({
    required ReleaseAssetInfo asset,
    required String targetVersion,
    required String expectedSha256,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    final Uri? uri = Uri.tryParse(asset.downloadUrl);
    if (uri == null || !updateService.isAllowedDownloadUrl(uri)) {
      throw const AppUpdateException('下载地址不受信任，已终止更新。');
    }
    final String safeVersion =
        targetVersion.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final String safeFileName =
        asset.name.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final Directory versionDir = Directory(
      '${_updateTempRoot.path}${Platform.pathSeparator}v$safeVersion',
    );
    await versionDir.create(recursive: true);

    final File finalFile =
        File('${versionDir.path}${Platform.pathSeparator}$safeFileName');
    final File partFile = File('${finalFile.path}.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }

    final HttpClient client = _createClient(const Duration(seconds: 20));
    IOSink? sink;
    try {
      final HttpClientResponse response = await _getWithAllowlistedRedirects(
        client: client,
        initialUri: uri,
        timeout: const Duration(seconds: 25),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AppUpdateException('下载更新包失败（HTTP ${response.statusCode}）。');
      }
      final int totalBytes =
          response.contentLength > 0 ? response.contentLength : asset.sizeBytes;
      final Sha256Hasher hasher = Sha256Hasher();
      sink = partFile.openWrite();
      int received = 0;
      DateTime lastEmit = DateTime.fromMillisecondsSinceEpoch(0);

      await for (final List<int> chunk in response) {
        if (isCancelled()) {
          throw const AppUpdateCancelledException();
        }
        sink.add(chunk);
        hasher.add(chunk);
        received += chunk.length;
        final DateTime now = DateTime.now();
        if (now.difference(lastEmit).inMilliseconds >= 60 ||
            (totalBytes > 0 && received >= totalBytes)) {
          lastEmit = now;
          onProgress(received, totalBytes);
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (isCancelled()) {
        throw const AppUpdateCancelledException();
      }
      onProgress(received, totalBytes > 0 ? totalBytes : received);

      final String actualSha256 = hasher.digestHex();
      if (actualSha256 != expectedSha256.trim().toLowerCase()) {
        await _tryDelete(partFile);
        throw const AppUpdateException('安装包完整性校验失败（SHA-256 不匹配），已自动清理临时文件。');
      }

      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await partFile.rename(finalFile.path);
      return finalFile.path;
    } on AppUpdateCancelledException {
      await _closeAndDelete(sink, partFile);
      rethrow;
    } on AppUpdateException {
      await _closeAndDelete(sink, partFile);
      rethrow;
    } on TimeoutException {
      await _closeAndDelete(sink, partFile);
      throw const AppUpdateException('下载超时，请重试或前往发布页手动下载。');
    } on SocketException {
      await _closeAndDelete(sink, partFile);
      throw const AppUpdateException('下载中断，请检查网络连接后重试。');
    } catch (error) {
      await _closeAndDelete(sink, partFile);
      throw AppUpdateException('下载更新包失败：$error');
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> launchUpdateHandoff({
    required AppInstallMode mode,
    required String downloadedFilePath,
    required String targetVersion,
  }) async {
    if (!Platform.isWindows) {
      throw const AppUpdateException('自动升级仅支持 Windows 桌面端。');
    }
    if (mode == AppInstallMode.development) {
      throw const AppUpdateException('当前为本地开发构建，请前往 GitHub Releases 手动下载体验。');
    }
    final File artifact = File(downloadedFilePath);
    if (!await artifact.exists()) {
      throw const AppUpdateException('找不到已下载的更新文件，请重新下载。');
    }

    final File scriptFile = File(
      '${_updateTempRoot.path}${Platform.pathSeparator}apply_update.ps1',
    );
    await scriptFile.parent.create(recursive: true);

    final String exePath = _resolvedExecutablePath;
    final String exeDir = File(exePath).parent.path;
    final String script = _buildUpdateScript(
      mode: mode,
      oldPid: processIdOverride ?? pid,
      downloadedFilePath: downloadedFilePath,
      exePath: exePath,
      exeDir: exeDir,
    );
    final List<int> utf8BomBytes = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(script)];
    await scriptFile.writeAsBytes(utf8BomBytes, flush: true);

    final bool launchedNatively = await _tryLaunchHiddenUpdater(
      workingDirectory: scriptFile.parent.path,
      scriptFileName: 'apply_update.ps1',
    );
    if (launchedNatively) {
      return;
    }

    await Process.start(
      'cmd.exe',
      <String>[
        '/d',
        '/c',
        'powershell.exe',
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        'apply_update.ps1',
      ],
      workingDirectory: scriptFile.parent.path,
      mode: ProcessStartMode.detached,
    );
  }

  Future<bool> _tryLaunchHiddenUpdater({
    required String workingDirectory,
    required String scriptFileName,
  }) async {
    final HiddenUpdaterLauncher? override = hiddenUpdaterLauncher;
    if (override != null) {
      return override(
        workingDirectory: workingDirectory,
        scriptFileName: scriptFileName,
      );
    }
    try {
      final bool? launched = await _windowHostChannel.invokeMethod<bool>(
        'launchHiddenUpdater',
        <String, Object>{
          'workingDirectory': workingDirectory,
          'scriptFileName': scriptFileName,
        },
      );
      return launched == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> openExternalUrl(String url) async {
    final Uri? uri = Uri.tryParse(url.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.toLowerCase() != 'github.com' ||
        !uri.path.toLowerCase().startsWith(
          '/${AppVersion.githubOwner.toLowerCase()}/${AppVersion.githubRepo.toLowerCase()}',
        )) {
      return;
    }
    if (!Platform.isWindows) return;
    await Process.start(
      'cmd.exe',
      <String>['/c', 'start', '', uri.toString()],
      mode: ProcessStartMode.detached,
    );
  }

  @override
  Future<void> cleanupStaleTempFiles() async {
    try {
      if (!await _updateTempRoot.exists()) return;
      final DateTime cutoff = DateTime.now().subtract(const Duration(hours: 6));
      await for (final FileSystemEntity entity in _updateTempRoot.list()) {
        try {
          final FileStat stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete(recursive: true);
          }
        } catch (_) {
          // Ignore locked temp items.
        }
      }
    } catch (_) {
      // Non-fatal startup housekeeping.
    }
  }

  Future<AppReleaseInfo?> _fetchLatestReleaseViaWebRedirect({
    required HttpClient client,
    required Duration timeout,
  }) async {
    final Uri webUri = AppVersion.latestReleaseWebUri;
    if (!updateService.isAllowedDownloadUrl(webUri)) {
      throw const AppUpdateException('GitHub 请求次数达到上限，请稍后再试或前往发布页查看。');
    }
    final HttpClientRequest request =
        await client.getUrl(webUri).timeout(timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
    request.headers.set(HttpHeaders.acceptHeader, 'text/html');
    final HttpClientResponse response = await request.close().timeout(timeout);
    final int code = response.statusCode;
    final String? location = response.headers.value(HttpHeaders.locationHeader);
    await response.drain<void>();

    if (code == 404) {
      return null;
    }
    if ((code == 301 || code == 302 || code == 303 || code == 307 || code == 308) &&
        location != null &&
        location.trim().isNotEmpty) {
      final Uri resolved = webUri.resolve(location.trim());
      if (!updateService.isAllowedDownloadUrl(resolved)) {
        throw const AppUpdateException('检测到不受信任的重定向地址，已终止更新。');
      }
      final List<String> segments = resolved.pathSegments
          .where((String segment) => segment.isNotEmpty)
          .toList();
      if (segments.length == 3 &&
          segments[0].toLowerCase() == AppVersion.githubOwner.toLowerCase() &&
          segments[1].toLowerCase() == AppVersion.githubRepo.toLowerCase() &&
          segments[2].toLowerCase() == 'releases') {
        return null;
      }
      final AppReleaseInfo? parsed = updateService.parseLatestReleaseRedirect(
        redirectTarget: resolved,
        githubOwner: AppVersion.githubOwner,
        githubRepo: AppVersion.githubRepo,
      );
      if (parsed != null) {
        return parsed;
      }
    }
    throw const AppUpdateException('GitHub 请求次数达到上限，请稍后再试或前往发布页查看。');
  }

  HttpClient _createClient(Duration timeout) {
    final HttpClient client = HttpClient();
    client.connectionTimeout = timeout;
    client.userAgent = _userAgent;
    return client;
  }

  Future<HttpClientResponse> _getWithAllowlistedRedirects({
    required HttpClient client,
    required Uri initialUri,
    String? accept,
    required Duration timeout,
  }) async {
    Uri current = initialUri;
    for (int hop = 0; hop <= _maxRedirects; hop++) {
      if (!updateService.isAllowedDownloadUrl(current)) {
        throw const AppUpdateException('检测到不受信任的重定向地址，已终止更新。');
      }
      final HttpClientRequest request =
          await client.getUrl(current).timeout(timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      if (accept != null) {
        request.headers.set(HttpHeaders.acceptHeader, accept);
      }
      final HttpClientResponse response = await request.close().timeout(timeout);
      final int code = response.statusCode;
      if (code == 301 || code == 302 || code == 303 || code == 307 || code == 308) {
        final String? location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || location.isEmpty) {
          throw const AppUpdateException('更新重定向响应无效。');
        }
        current = current.resolve(location);
        continue;
      }
      return response;
    }
    throw const AppUpdateException('下载重定向次数过多，请前往发布页手动下载。');
  }

  String _psQuote(String value) => "'${value.replaceAll("'", "''")}'";

  String _buildUpdateScript({
    required AppInstallMode mode,
    required int oldPid,
    required String downloadedFilePath,
    required String exePath,
    required String exeDir,
  }) {
    final String qArtifact = _psQuote(downloadedFilePath);
    final String qExe = _psQuote(exePath);
    final String qDir = _psQuote(exeDir);
    final String modeLabel = mode == AppInstallMode.installed ? 'installed' : 'portable';
    final String applyBody = mode == AppInstallMode.installed
        ? '''
  \$innoLog = Join-Path \$PSScriptRoot 'inno_setup.log'
  Write-Log 'Launching Inno Setup installer'
  \$p = Start-Process -FilePath $qArtifact -ArgumentList '/SP-','/SILENT','/SUPPRESSMSGBOXES','/CLOSEAPPLICATIONS','/NORESTART',"/LOG=`"\$innoLog`"" -Wait -PassThru
  Write-Log "Installer exited with code \$(\$p.ExitCode)"
  if (\$p.ExitCode -eq 0 -and (Test-Path $qExe)) {
    Write-Log 'Relaunching PlanTree'
    Start-Process -FilePath $qExe -WorkingDirectory $qDir
  }
'''
        : '''
  \$stage = Join-Path \$env:TEMP ('PlanTreeUpdateStage_' + [guid]::NewGuid().ToString('N'))
  try {
    Write-Log 'Extracting portable archive'
    Expand-Archive -Path $qArtifact -DestinationPath \$stage -Force
    \$src = Join-Path \$stage 'PlanTree'
    if (-not (Test-Path \$src)) { \$src = \$stage }
    Write-Log 'Copying portable files'
    Copy-Item -Path (Join-Path \$src '*') -Destination $qDir -Recurse -Force
    if (Test-Path $qExe) {
      Write-Log 'Relaunching PlanTree'
      Start-Process -FilePath $qExe -WorkingDirectory $qDir
    }
  } finally {
    Remove-Item -Path \$stage -Recurse -Force -ErrorAction SilentlyContinue
  }
''';

    return '''
\$ErrorActionPreference = 'Stop'
\$logPath = Join-Path \$PSScriptRoot 'update.log'
function Write-Log([string]\$msg) {
  try {
    Add-Content -Path \$logPath -Value ("\$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff') \$msg") -Encoding UTF8
  } catch {}
}
Write-Log 'Updater started (mode=$modeLabel, waiting for PID $oldPid)'
try {
  for (\$i = 0; \$i -lt 60; \$i++) {
    if (-not (Get-Process -Id $oldPid -ErrorAction SilentlyContinue)) { break }
    Start-Sleep -Milliseconds 250
  }
  Start-Sleep -Milliseconds 300
$applyBody
} catch {
  Write-Log "ERROR: \$(\$_.Exception.Message)"
  exit 1
}
''';
  }

  Future<void> _closeAndDelete(IOSink? sink, File file) async {
    try {
      await sink?.close();
    } catch (_) {}
    await _tryDelete(file);
  }

  Future<void> _tryDelete(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
