import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/config/app_version.dart';
import 'package:plantree/core/platform/app_update_prefs_store.dart';
import 'package:plantree/core/platform/windows_app_update_gateway.dart';
import 'package:plantree/domain/models/app_update_models.dart';
import 'package:plantree/domain/services/app_update_service.dart';

void main() {
  const AppUpdateService service = AppUpdateService();

  test('AppVersion.defaultVersion stays in sync with pubspec.yaml', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final RegExpMatch? match =
        RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)', multiLine: true)
            .firstMatch(pubspec);
    expect(match, isNotNull);
    expect(AppVersion.defaultVersion, match!.group(1));
  });

  test('SemanticVersion parses and compares versions accurately', () {
    final SemanticVersion v100 = SemanticVersion.tryParse('1.0.0')!;
    final SemanticVersion v101 = SemanticVersion.tryParse('v1.0.1+2')!;
    final SemanticVersion v120 = SemanticVersion.tryParse('1.2.0')!;
    final SemanticVersion v1100 = SemanticVersion.tryParse('1.10.0')!;
    final SemanticVersion v200 = SemanticVersion.tryParse('v2.0.0')!;

    expect(v101 > v100, isTrue);
    expect(v1100 > v120, isTrue);
    expect(v200 > v1100, isTrue);
    expect(SemanticVersion.tryParse('1.0.0') == SemanticVersion.tryParse('v1.0.0+9'), isTrue);
    expect(SemanticVersion.tryParse('not-a-version'), isNull);
    expect(SemanticVersion.tryParse('v1.2.0-beta.1'), isNull);
  });

  test('parseGitHubReleaseJson extracts trusted assets and ignores drafts/prereleases', () {
    final Map<String, Object?> payload = <String, Object?>{
      'tag_name': 'v1.2.0',
      'name': 'PlanTree v1.2.0',
      'body': '新增自动更新与多项优化',
      'html_url': 'https://github.com/se-treasurew/PlanTree/releases/tag/v1.2.0',
      'published_at': '2026-12-05T10:00:00Z',
      'draft': false,
      'prerelease': false,
      'assets': <Object?>[
        <String, Object?>{
          'name': 'PlanTree-v1.2.0-windows-x64-setup.exe',
          'browser_download_url':
              'https://github.com/se-treasurew/PlanTree/releases/download/v1.2.0/PlanTree-v1.2.0-windows-x64-setup.exe',
          'size': 12345678,
        },
        <String, Object?>{
          'name': 'PlanTree-v1.2.0-windows-x64-portable.zip',
          'browser_download_url':
              'https://github.com/se-treasurew/PlanTree/releases/download/v1.2.0/PlanTree-v1.2.0-windows-x64-portable.zip',
          'size': 13456789,
        },
        <String, Object?>{
          'name': 'SHA256SUMS.txt',
          'browser_download_url':
              'https://github.com/se-treasurew/PlanTree/releases/download/v1.2.0/SHA256SUMS.txt',
          'size': 213,
        },
        <String, Object?>{
          'name': 'evil-setup.exe',
          'browser_download_url': 'https://evil.example.com/setup.exe',
          'size': 100,
        },
      ],
    };

    final AppReleaseInfo? release = service.parseGitHubReleaseJson(payload);
    expect(release, isNotNull);
    expect(release!.version, '1.2.0');
    expect(release.installerAsset?.name, 'PlanTree-v1.2.0-windows-x64-setup.exe');
    expect(release.portableAsset?.name, 'PlanTree-v1.2.0-windows-x64-portable.zip');
    expect(release.checksumAsset?.name, 'SHA256SUMS.txt');
    expect(service.isUpdateAvailable('1.0.0', release), isTrue);
    expect(service.isUpdateAvailable('1.2.0', release), isFalse);
    expect(service.selectAssetForMode(release, AppInstallMode.installed)?.name,
        'PlanTree-v1.2.0-windows-x64-setup.exe');
    expect(service.selectAssetForMode(release, AppInstallMode.portable)?.name,
        'PlanTree-v1.2.0-windows-x64-portable.zip');
    expect(service.selectAssetForMode(release, AppInstallMode.development), isNull);

    expect(service.parseGitHubReleaseJson(<String, Object?>{...payload, 'draft': true}), isNull);
    expect(service.parseGitHubReleaseJson(<String, Object?>{...payload, 'prerelease': true}), isNull);
  });

  test('parseSha256Sums and isAllowedDownloadUrl enforce strict integrity rules', () {
    final Map<String, String> sums = service.parseSha256Sums('''
5574033ba04a7d90a9898f1d2e6668dec431d9f5150a86288b3fad840fef551a  PlanTree-v1.0.0-windows-x64-setup.exe\r
8D106C8ED0044A35F6EFE354ED793A786B1890439C07D9441AFAA02118628F27 *PlanTree-v1.0.0-windows-x64-portable.zip
invalid line
''');
    expect(sums.length, 2);
    expect(
      sums['PlanTree-v1.0.0-windows-x64-portable.zip'],
      '8d106c8ed0044a35f6efe354ed793a786b1890439c07d9441afaa02118628f27',
    );

    expect(service.isAllowedDownloadUrl(Uri.parse('https://github.com/se-treasurew/PlanTree')), isTrue);
    expect(service.isAllowedDownloadUrl(Uri.parse('https://objects.githubusercontent.com/foo')), isTrue);
    expect(service.isAllowedDownloadUrl(Uri.parse('https://release-assets.githubusercontent.com/bar')), isTrue);
    expect(service.isAllowedDownloadUrl(Uri.parse('http://github.com/se-treasurew/PlanTree')), isFalse);
    expect(service.isAllowedDownloadUrl(Uri.parse('https://github.com.evil.com/a')), isFalse);
  });

  test('auto-check throttle, skip version, and 24h snooze rules work accurately', () {
    final DateTime t0 = DateTime.utc(2026, 12, 2, 10, 0);
    const AppReleaseInfo rel110 = AppReleaseInfo(
      version: '1.1.0',
      tagName: 'v1.1.0',
      title: 'v1.1.0',
      notes: 'notes',
      releaseUrl: 'https://github.com/se-treasurew/PlanTree/releases/tag/v1.1.0',
    );
    const AppReleaseInfo rel120 = AppReleaseInfo(
      version: '1.2.0',
      tagName: 'v1.2.0',
      title: 'v1.2.0',
      notes: 'notes',
      releaseUrl: 'https://github.com/se-treasurew/PlanTree/releases/tag/v1.2.0',
    );

    expect(service.shouldRunAutoCheck(prefs: const AppUpdatePrefs(), now: t0), isTrue);
    expect(
      service.shouldRunAutoCheck(
        prefs: const AppUpdatePrefs(autoCheckEnabled: false),
        now: t0,
      ),
      isFalse,
    );
    final AppUpdatePrefs checked6hAgo = AppUpdatePrefs(
      lastCheckedAtMs: t0.subtract(const Duration(hours: 6)).millisecondsSinceEpoch,
    );
    expect(service.shouldRunAutoCheck(prefs: checked6hAgo, now: t0), isFalse);
    final AppUpdatePrefs checked12hAgo = AppUpdatePrefs(
      lastCheckedAtMs: t0.subtract(const Duration(hours: 12)).millisecondsSinceEpoch,
    );
    expect(service.shouldRunAutoCheck(prefs: checked12hAgo, now: t0), isTrue);

    // Skipped v1.1.0 suppresses v1.1.0 but prompts again on v1.2.0.
    const AppUpdatePrefs skipped110 = AppUpdatePrefs(skippedVersion: '1.1.0');
    expect(
      service.shouldShowAutoPrompt(
        prefs: skipped110,
        currentVersion: '1.0.0',
        release: rel110,
        now: t0,
      ),
      isFalse,
    );
    expect(
      service.shouldShowAutoPrompt(
        prefs: skipped110,
        currentVersion: '1.0.0',
        release: rel120,
        now: t0,
      ),
      isTrue,
    );

    // Snoozed until t0 + 24h suppresses during snooze and resumes at t0 + 24h.
    final AppUpdatePrefs snoozed = AppUpdatePrefs(
      snoozedUntilMs: t0.add(const Duration(hours: 24)).millisecondsSinceEpoch,
    );
    expect(
      service.shouldShowAutoPrompt(
        prefs: snoozed,
        currentVersion: '1.0.0',
        release: rel110,
        now: t0.add(const Duration(hours: 23)),
      ),
      isFalse,
    );
    expect(
      service.shouldShowAutoPrompt(
        prefs: snoozed,
        currentVersion: '1.0.0',
        release: rel110,
        now: t0.add(const Duration(hours: 24)),
      ),
      isTrue,
    );
  });

  test('FileAppUpdatePrefsStore persists JSON and recovers cleanly from corrupt files', () async {
    final Directory dir = await Directory.systemTemp.createTemp('plantree_update_prefs_');
    addTearDown(() => dir.delete(recursive: true));
    final File file = File('${dir.path}${Platform.pathSeparator}update_prefs.json');
    final FileAppUpdatePrefsStore store = FileAppUpdatePrefsStore(file: file);

    expect((await store.load()).autoCheckEnabled, isTrue);

    const AppUpdatePrefs saved = AppUpdatePrefs(
      autoCheckEnabled: false,
      skippedVersion: '1.1.0',
      snoozedUntilMs: 1700000000000,
      lastCheckedAtMs: 1699990000000,
    );
    await store.save(saved);
    final AppUpdatePrefs loaded = await store.load();
    expect(loaded.autoCheckEnabled, isFalse);
    expect(loaded.skippedVersion, '1.1.0');
    expect(loaded.snoozedUntilMs, 1700000000000);
    expect(loaded.lastCheckedAtMs, 1699990000000);

    await file.writeAsString('{corrupt-json');
    final AppUpdatePrefs recovered = await store.load();
    expect(recovered.autoCheckEnabled, isTrue);
    expect(recovered.skippedVersion, isNull);
  });

  test('WindowsAppUpdateGateway.detectInstallMode distinguishes installed, dev, and portable', () async {
    final Directory root = await Directory.systemTemp.createTemp('plantree_mode_test_');
    addTearDown(() => root.delete(recursive: true));

    final Directory installedDir = await Directory('${root.path}${Platform.pathSeparator}installed').create();
    await File('${installedDir.path}${Platform.pathSeparator}unins000.exe').writeAsString('stub');
    final WindowsAppUpdateGateway installedGw = WindowsAppUpdateGateway(
      resolvedExecutablePath: '${installedDir.path}${Platform.pathSeparator}plantree.exe',
    );
    expect(installedGw.detectInstallMode(), AppInstallMode.installed);

    final Directory devRoot = await Directory('${root.path}${Platform.pathSeparator}repo').create();
    await File('${devRoot.path}${Platform.pathSeparator}pubspec.yaml').writeAsString('name: plantree');
    final Directory devExeDir = await Directory('${devRoot.path}${Platform.pathSeparator}build${Platform.pathSeparator}Release').create(recursive: true);
    final WindowsAppUpdateGateway devGw = WindowsAppUpdateGateway(
      resolvedExecutablePath: '${devExeDir.path}${Platform.pathSeparator}plantree.exe',
    );
    expect(devGw.detectInstallMode(), AppInstallMode.development);

    final Directory portableDir = await Directory('${root.path}${Platform.pathSeparator}portable').create();
    final WindowsAppUpdateGateway portableGw = WindowsAppUpdateGateway(
      resolvedExecutablePath: '${portableDir.path}${Platform.pathSeparator}plantree.exe',
    );
    expect(portableGw.detectInstallMode(), AppInstallMode.portable);
  });

  test('parseLatestReleaseRedirect builds deterministic assets and enforces host/repo rules', () {
    final AppReleaseInfo? release = service.parseLatestReleaseRedirect(
      redirectTarget: Uri.parse(
        'https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.1',
      ),
      githubOwner: 'se-treasurew',
      githubRepo: 'PlanTree',
    );
    expect(release, isNotNull);
    expect(release!.version, '2.0.1');
    expect(release.tagName, 'v2.0.1');
    expect(
      release.installerAsset?.downloadUrl,
      'https://github.com/se-treasurew/PlanTree/releases/download/v2.0.1/PlanTree-v2.0.1-windows-x64-setup.exe',
    );
    expect(
      release.portableAsset?.downloadUrl,
      'https://github.com/se-treasurew/PlanTree/releases/download/v2.0.1/PlanTree-v2.0.1-windows-x64-portable.zip',
    );
    expect(
      release.checksumAsset?.downloadUrl,
      'https://github.com/se-treasurew/PlanTree/releases/download/v2.0.1/SHA256SUMS.txt',
    );
    expect(service.isAllowedDownloadUrl(Uri.parse(release.installerAsset!.downloadUrl)), isTrue);
    expect(service.isUpdateAvailable('2.0.0', release), isTrue);

    expect(
      service.parseLatestReleaseRedirect(
        redirectTarget: Uri.parse(
          'https://github.com/se-treasurew/PlanTree/releases/tag/v2.0.1-rc.1',
        ),
        githubOwner: 'se-treasurew',
        githubRepo: 'PlanTree',
      ),
      isNull,
    );
    expect(
      service.parseLatestReleaseRedirect(
        redirectTarget: Uri.parse(
          'https://github.com/other/PlanTree/releases/tag/v2.0.1',
        ),
        githubOwner: 'se-treasurew',
        githubRepo: 'PlanTree',
      ),
      isNull,
    );
    expect(
      service.parseLatestReleaseRedirect(
        redirectTarget: Uri.parse(
          'https://evil.example.com/se-treasurew/PlanTree/releases/tag/v2.0.1',
        ),
        githubOwner: 'se-treasurew',
        githubRepo: 'PlanTree',
      ),
      isNull,
    );
  });

  test(
    'WindowsAppUpdateGateway.launchUpdateHandoff executes detached script even with spaces and CJK temp paths',
    () async {
      final Directory base = await Directory.systemTemp.createTemp('plantree_handoff_');
      addTearDown(() async {
        try {
          await base.delete(recursive: true);
        } catch (_) {}
      });
      final Directory tempRoot = await Directory(
        '${base.path}${Platform.pathSeparator}update dir 中文',
      ).create(recursive: true);
      final File marker = File('${base.path}${Platform.pathSeparator}installer_ran.txt');
      final File stubInstaller = File('${tempRoot.path}${Platform.pathSeparator}stub_setup.cmd');
      await stubInstaller.writeAsString(
        '@echo off\r\nchcp 65001 >nul\r\necho ARGS=%* > "${marker.path}"\r\nexit /b 0\r\n',
        flush: true,
      );

      final WindowsAppUpdateGateway gateway = WindowsAppUpdateGateway(
        resolvedExecutablePath: '${base.path}${Platform.pathSeparator}missing_plantree.exe',
        tempRootOverride: tempRoot,
        processIdOverride: 99999999,
      );

      await gateway.launchUpdateHandoff(
        mode: AppInstallMode.installed,
        downloadedFilePath: stubInstaller.path,
        targetVersion: '2.0.1',
      );

      final File logFile = File('${tempRoot.path}${Platform.pathSeparator}update.log');
      final DateTime deadline = DateTime.now().add(const Duration(seconds: 10));
      while (DateTime.now().isBefore(deadline)) {
        if (await marker.exists() &&
            await logFile.exists() &&
            (await logFile.readAsString()).contains('Installer exited with code 0')) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }

      expect(await marker.exists(), isTrue, reason: 'Detached updater script must invoke installer');
      final String argsText = await marker.readAsString();
      expect(argsText, contains('/SILENT'));
      expect(argsText, contains('/NORESTART'));
      expect(argsText, contains('/LOG='));
      final String logText = await logFile.readAsString();
      expect(logText, contains('Updater started (mode=installed'));
      expect(logText, contains('Installer exited with code 0'));
    },
    skip: !Platform.isWindows,
  );
}
