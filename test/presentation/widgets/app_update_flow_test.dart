import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/app_update_gateway.dart';
import 'package:plantree/core/platform/app_update_prefs_store.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/app_update_models.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/app_update_provider.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

class _SpyLifecycleService extends NoopDesktopLifecycleService {
  int exitCalls = 0;

  @override
  Future<void> exitApplication() async {
    exitCalls++;
  }
}

class _FakeUpdateGateway implements AppUpdateGateway {
  _FakeUpdateGateway({
    this.releaseToReturn,
    this.mode = AppInstallMode.installed,
  });

  final AppInstallMode mode;
  AppReleaseInfo? releaseToReturn;
  Object? fetchError;
  Object? downloadError;
  Map<String, String> checksums = const <String, String>{
    'PlanTree-v1.1.0-windows-x64-setup.exe':
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    'PlanTree-v1.1.0-android-universal.apk':
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  };
  int fetchCalls = 0;
  int handoffCalls = 0;
  String? lastHandoffPath;
  String? lastOpenedUrl;
  Completer<void>? downloadGate;

  @override
  AppInstallMode detectInstallMode() => mode;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    fetchCalls++;
    if (fetchError != null) throw fetchError!;
    return releaseToReturn;
  }

  @override
  Future<Map<String, String>> fetchSha256Sums(
    ReleaseAssetInfo asset, {
    Duration timeout = const Duration(seconds: 12),
  }) async => <String, String>{
    asset.name:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    ...checksums,
  };

  @override
  Future<String> downloadAndVerifyAsset({
    required ReleaseAssetInfo asset,
    required String targetVersion,
    required String expectedSha256,
    required void Function(int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    onProgress(500, 1000);
    if (downloadGate != null) {
      await downloadGate!.future;
    }
    if (isCancelled()) {
      throw const AppUpdateCancelledException();
    }
    if (downloadError != null) {
      throw downloadError!;
    }
    onProgress(1000, 1000);
    return 'C:\\Temp\\PlanTreeUpdate\\v$targetVersion\\${asset.name}';
  }

  @override
  Future<void> launchUpdateHandoff({
    required AppInstallMode mode,
    required String downloadedFilePath,
    required String targetVersion,
  }) async {
    handoffCalls++;
    lastHandoffPath = downloadedFilePath;
  }

  @override
  Future<void> openExternalUrl(String url) async {
    lastOpenedUrl = url;
  }

  @override
  Future<void> cleanupStaleTempFiles() async {}
}

AppReleaseInfo _sampleRelease(
  String version, {
  bool includeAndroid = true,
}) => AppReleaseInfo(
  version: version,
  tagName: 'v$version',
  title: 'PlanTree v$version',
  notes: '修复若干问题，提升体验。',
  releaseUrl: 'https://github.com/se-treasurew/PlanTree/releases/tag/v$version',
  publishedAt: DateTime(2026, 12, 3),
  installerAsset: ReleaseAssetInfo(
    name: 'PlanTree-v$version-windows-x64-setup.exe',
    downloadUrl:
        'https://github.com/se-treasurew/PlanTree/releases/download/v$version/PlanTree-v$version-windows-x64-setup.exe',
    sizeBytes: 12000000,
  ),
  androidAsset: includeAndroid
      ? ReleaseAssetInfo(
          name: 'PlanTree-v$version-android-universal.apk',
          downloadUrl:
              'https://github.com/se-treasurew/PlanTree/releases/download/v$version/PlanTree-v$version-android-universal.apk',
          sizeBytes: 65400020,
        )
      : null,
  checksumAsset: ReleaseAssetInfo(
    name: 'SHA256SUMS.txt',
    downloadUrl:
        'https://github.com/se-treasurew/PlanTree/releases/download/v$version/SHA256SUMS.txt',
    sizeBytes: 213,
  ),
);

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<
    ({
      AppDatabase db,
      _SpyLifecycleService lifecycle,
      InMemoryAppUpdatePrefsStore store,
    })
  >
  pumpApp(
    WidgetTester tester, {
    required _FakeUpdateGateway gateway,
    AppUpdatePrefs initialPrefs = const AppUpdatePrefs(),
    DateTime? clockNow,
    bool mobile = false,
  }) async {
    tester.view.physicalSize = mobile
        ? const Size(390, 780)
        : const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final AppDatabase db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    final _SpyLifecycleService lifecycle = _SpyLifecycleService();
    final InMemoryAppUpdatePrefsStore store = InMemoryAppUpdatePrefsStore(
      initialPrefs,
    );

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await db.close();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(LocalTaskRepository(db)),
          settingsRepositoryProvider.overrideWithValue(
            LocalSettingsRepository(db),
          ),
          desktopLifecycleServiceProvider.overrideWithValue(lifecycle),
          localClockProvider.overrideWithValue(
            () => clockNow ?? DateTime(2026, 12, 2, 10, 0),
          ),
          appCurrentVersionProvider.overrideWithValue('1.0.0'),
          appUpdatePrefsStoreProvider.overrideWithValue(store),
          appUpdatePrefsInitialProvider.overrideWithValue(initialPrefs),
          appUpdateGatewayProvider.overrideWithValue(gateway),
          appUpdateAutoCheckDelayProvider.overrideWithValue(Duration.zero),
        ],
        child: mobile
            ? const PlanTreeApp(workspace: MobileWorkspace())
            : const PlanTreeApp(),
      ),
    );
    await tester.pumpAndSettle();
    return (db: db, lifecycle: lifecycle, store: store);
  }

  testWidgets(
    'Android update actions are reachable on a narrow phone and in landscape',
    (tester) async {
      final gateway = _FakeUpdateGateway(
        releaseToReturn: _sampleRelease('1.1.0'),
        mode: AppInstallMode.android,
      );
      final env = await pumpApp(tester, gateway: gateway, mobile: true);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final size in [const Size(320, 610), const Size(680, 320)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        for (final key in ['open_web', 'skip', 'snooze', 'install']) {
          final item = find.byKey(ValueKey('update_dialog_$key'));
          await tester.ensureVisible(item);
          await tester.pumpAndSettle();
          expect(item.hitTestable(), findsOneWidget);
          expect(tester.getSize(item).height, greaterThanOrEqualTo(48));
        }
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byKey(const ValueKey('update_dialog_install')));
      await tester.pumpAndSettle();
      expect(gateway.handoffCalls, 1);
      expect(env.lifecycle.exitCalls, 0);
    },
  );

  testWidgets(
    'auto-check prompts on newer release, snooze hides dialog for 24h while keeping subtle Settings dot',
    (WidgetTester tester) async {
      final _FakeUpdateGateway gateway = _FakeUpdateGateway(
        releaseToReturn: _sampleRelease('1.1.0'),
      );
      final env = await pumpApp(tester, gateway: gateway);

      expect(gateway.fetchCalls, 1);
      expect(
        find.byKey(const ValueKey<String>('app_update_dialog')),
        findsOneWidget,
      );
      expect(find.text('PlanTree v1.0.0 → v1.1.0'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('update_dialog_snooze')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('app_update_dialog')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('nav_update_badge_dot')),
        findsOneWidget,
      );
      expect((await env.store.load()).snoozedUntilMs, isNotNull);
    },
  );

  testWidgets(
    'skipping version hides auto-prompt and dot, Settings allows clearing skip and manual check/update',
    (WidgetTester tester) async {
      final _FakeUpdateGateway gateway = _FakeUpdateGateway(
        releaseToReturn: _sampleRelease('1.1.0'),
      );
      final env = await pumpApp(tester, gateway: gateway);

      expect(
        find.byKey(const ValueKey<String>('app_update_dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('update_dialog_skip')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('app_update_dialog')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('nav_update_badge_dot')),
        findsNothing,
      );
      expect((await env.store.load()).skippedVersion, '1.1.0');

      // Go to Settings -> shows skipped banner and manual update button.
      await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('settings_check_update_button')),
        200,
      );
      expect(find.textContaining('已跳过 v1.1.0'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey<String>('settings_open_update_dialog_button'),
        ),
        findsOneWidget,
      );

      // Clear skipped version -> dot returns.
      await tester.tap(
        find.byKey(const ValueKey<String>('settings_clear_skipped_version')),
      );
      await tester.pumpAndSettle();
      expect((await env.store.load()).skippedVersion, isNull);
      expect(
        find.byKey(const ValueKey<String>('nav_update_badge_dot')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'disabling auto-check skips startup fetch while manual check works and handles errors',
    (WidgetTester tester) async {
      final _FakeUpdateGateway gateway = _FakeUpdateGateway(
        releaseToReturn: _sampleRelease('1.1.0'),
      );
      await pumpApp(
        tester,
        gateway: gateway,
        initialPrefs: const AppUpdatePrefs(autoCheckEnabled: false),
      );

      expect(gateway.fetchCalls, 0);
      expect(
        find.byKey(const ValueKey<String>('app_update_dialog')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('settings_check_update_button')),
        200,
      );

      gateway.fetchError = const AppUpdateException('连接 GitHub 超时，请检查网络或稍后再试。');
      await tester.tap(
        find.byKey(const ValueKey<String>('settings_check_update_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('连接 GitHub 超时，请检查网络或稍后再试。'), findsOneWidget);

      gateway.fetchError = null;
      await tester.tap(
        find.byKey(const ValueKey<String>('settings_check_update_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('更新至 v1.1.0'), findsOneWidget);
    },
  );

  testWidgets(
    'Update Now shows download progress, surfaces SHA-256 errors, and hands off + exits cleanly on success',
    (WidgetTester tester) async {
      final _FakeUpdateGateway gateway = _FakeUpdateGateway(
        releaseToReturn: _sampleRelease('1.1.0'),
      );
      final env = await pumpApp(tester, gateway: gateway);

      // First test SHA-256 mismatch error handling.
      gateway.downloadError = const AppUpdateException(
        '安装包完整性校验失败（SHA-256 不匹配），已自动清理临时文件。',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('update_dialog_install')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('SHA-256 不匹配'), findsOneWidget);
      expect(find.text('重试更新'), findsOneWidget);
      expect(gateway.handoffCalls, 0);
      expect(env.lifecycle.exitCalls, 0);

      // Retry with valid download gated mid-flight to verify progress UI & handoff.
      gateway.downloadError = null;
      gateway.downloadGate = Completer<void>();
      await tester.tap(
        find.byKey(const ValueKey<String>('update_dialog_install')),
      );
      await tester.pump();
      expect(find.textContaining('正在下载更新… 50%'), findsOneWidget);

      gateway.downloadGate!.complete();
      await tester.pumpAndSettle();
      expect(gateway.handoffCalls, 1);
      expect(env.lifecycle.exitCalls, 1);
    },
  );

  testWidgets(
    'Android auto-check, mobile settings, and installer handoff never exit the desktop lifecycle',
    (WidgetTester tester) async {
      final _FakeUpdateGateway gateway = _FakeUpdateGateway(
        releaseToReturn: _sampleRelease('1.1.0'),
        mode: AppInstallMode.android,
      );
      final env = await pumpApp(tester, gateway: gateway, mobile: true);

      expect(gateway.fetchCalls, 1);
      expect(
        find.byKey(const ValueKey<String>('app_update_dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('Android 系统安装器'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('update_dialog_install')),
      );
      await tester.pumpAndSettle();
      expect(gateway.handoffCalls, 1);
      expect(
        gateway.lastHandoffPath,
        endsWith('PlanTree-v1.1.0-android-universal.apk'),
      );
      expect(env.lifecycle.exitCalls, 0);
      expect(
        find.byKey(const ValueKey<String>('update_dialog_install')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('update_dialog_snooze')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('mobile_nav_settings')),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('settings_check_update_button')),
        200,
      );
      expect(
        find.byKey(const ValueKey<String>('setting_toggle_auto_update')),
        findsOneWidget,
      );
      expect(find.textContaining('Android'), findsWidgets);
      expect(
        tester
            .getSize(
              find.byKey(
                const ValueKey<String>('settings_check_update_button'),
              ),
            )
            .height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Android release without APK stays silent and offers no install action',
    (WidgetTester tester) async {
      final _FakeUpdateGateway gateway = _FakeUpdateGateway(
        releaseToReturn: _sampleRelease('1.1.0', includeAndroid: false),
        mode: AppInstallMode.android,
      );
      await pumpApp(tester, gateway: gateway, mobile: true);

      expect(gateway.fetchCalls, 1);
      expect(
        find.byKey(const ValueKey<String>('app_update_dialog')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('mobile_nav_settings')),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('settings_check_update_button')),
        200,
      );
      expect(find.textContaining('未提供 Android APK'), findsOneWidget);
      expect(
        find.byKey(
          const ValueKey<String>('settings_open_update_dialog_button'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('settings_open_releases_button')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
