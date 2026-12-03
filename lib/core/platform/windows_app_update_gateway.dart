import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../domain/models/app_update_models.dart';
import '../../domain/services/app_update_service.dart';
import 'app_update_gateway.dart';
import 'app_update_http_gateway.dart';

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

  late final AppUpdateHttpGateway _http = AppUpdateHttpGateway(
    updateService: updateService,
  );

  static const MethodChannel _windowHostChannel = MethodChannel(
    'com.plantree.app/window_host',
  );

  Directory get _updateTempRoot =>
      tempRootOverride ??
      Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}PlanTreeUpdate',
      );

  @override
  AppInstallMode detectInstallMode() {
    try {
      final File exeFile = File(_resolvedExecutablePath);
      final Directory exeDir = exeFile.parent;
      final File uninstaller = File(
        '${exeDir.path}${Platform.pathSeparator}unins000.exe',
      );
      if (uninstaller.existsSync()) {
        return AppInstallMode.installed;
      }
      Directory current = exeDir;
      for (int depth = 0; depth < 6; depth++) {
        final File pubspec = File(
          '${current.path}${Platform.pathSeparator}pubspec.yaml',
        );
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
  }) => _http.downloadAndVerifyAsset(
    updateTempRoot: _updateTempRoot,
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
    if (!Platform.isWindows) {
      throw const AppUpdateException('自动升级仅支持 Windows 桌面端。');
    }
    if (mode == AppInstallMode.development) {
      throw const AppUpdateException('当前为本地开发构建，请前往 GitHub Releases 手动下载体验。');
    }
    if (mode != AppInstallMode.installed && mode != AppInstallMode.portable) {
      throw const AppUpdateException('当前安装模式不支持 Windows 更新程序。');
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
    final List<int> utf8BomBytes = <int>[
      0xEF,
      0xBB,
      0xBF,
      ...utf8.encode(script),
    ];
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
    if (!_http.isTrustedExternalUrl(url) || !Platform.isWindows) return;
    await Process.start('cmd.exe', <String>[
      '/c',
      'start',
      '',
      Uri.parse(url.trim()).toString(),
    ], mode: ProcessStartMode.detached);
  }

  @override
  Future<void> cleanupStaleTempFiles() =>
      _http.cleanupStaleTempFiles(_updateTempRoot);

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
    final String modeLabel = mode == AppInstallMode.installed
        ? 'installed'
        : 'portable';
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
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($qArtifact, \$stage)
    \$src = Join-Path \$stage 'PlanTree'
    if (-not (Test-Path -LiteralPath \$src)) { \$src = \$stage }
    Write-Log 'Copying portable files'
    Get-ChildItem -LiteralPath \$src -Force | ForEach-Object {
      Copy-Item -LiteralPath \$_.FullName -Destination $qDir -Recurse -Force
    }
    if (Test-Path -LiteralPath $qExe) {
      Write-Log 'Relaunching PlanTree'
      Start-Process -FilePath $qExe -WorkingDirectory $qDir
    }
  } finally {
    Remove-Item -LiteralPath \$stage -Recurse -Force -ErrorAction SilentlyContinue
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
}
