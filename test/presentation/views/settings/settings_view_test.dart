import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/views/settings/settings_segmented_control.dart';
import 'package:plantree/presentation/views/settings/settings_view.dart';
import 'package:plantree/presentation/widgets/desktop_status_panel.dart';

const ValueKey<String> _closeSelectorKey = ValueKey<String>(
  'setting_window_close_behavior',
);

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('selects and saves the window close behavior in Settings', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final AppDatabase db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await db.close();
    });
    final LocalSettingsRepository repository = LocalSettingsRepository(db);
    final NoopDesktopLifecycleService lifecycle = NoopDesktopLifecycleService(
      isDesktopSupported: true,
      isTrayActive: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(lifecycle),
          settingsRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: AppTheme.crispLight(),
          home: const Scaffold(body: SettingsView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('托盘已就绪'), findsNothing);
    expect(find.byKey(const ValueKey<String>('desktop_actions_menu')), findsNothing);

    final Finder selector = find.byKey(_closeSelectorKey);
    WindowCloseBehavior selected() => tester
        .widget<SettingsSegmentedControl<WindowCloseBehavior>>(selector)
        .value;

    expect(selected(), WindowCloseBehavior.ask);

    for (final WindowCloseBehavior behavior in <WindowCloseBehavior>[
      WindowCloseBehavior.hideToTray,
      WindowCloseBehavior.exit,
      WindowCloseBehavior.ask,
    ]) {
      final Finder segment = find.byKey(
        ValueKey<String>('setting_close_${behavior.name}'),
      );
      await tester.ensureVisible(segment);
      await tester.tap(segment);
      await tester.pumpAndSettle();

      final AppSettings settings = await repository.getSettings();
      expect(settings.windowCloseBehavior, behavior);
      expect(selected(), behavior);
    }

    // Toggle desktop today note switch in Settings -> 桌面与后台
    final Finder noteToggle = find.byKey(
      const ValueKey<String>('setting_toggle_desktop_note'),
    );
    await tester.ensureVisible(noteToggle);
    await tester.tap(noteToggle);
    await tester.pumpAndSettle();
    expect((await repository.getSettings()).desktopNoteEnabled, isTrue);

    // Adjust timeline drag-lock threshold (default 40% -> +5% -> 45%, -5% -> 40%)
    final Finder thresholdInc = find.byKey(
      const ValueKey<String>('setting_threshold_inc'),
    );
    await tester.ensureVisible(thresholdInc);
    expect(find.text('40%'), findsOneWidget);
    await tester.tap(thresholdInc);
    await tester.pumpAndSettle();
    expect((await repository.getSettings()).timelineDragLockThresholdPercent, 45);
    expect(find.text('45%'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('setting_threshold_dec')));
    await tester.pumpAndSettle();
    expect((await repository.getSettings()).timelineDragLockThresholdPercent, 40);

    // Turning off zoom/pan disables the threshold control cleanly
    final Finder zoomToggle = find.byKey(
      const ValueKey<String>('setting_toggle_timeline_zoom_pan'),
    );
    await tester.ensureVisible(zoomToggle);
    await tester.tap(zoomToggle);
    await tester.pumpAndSettle();
    expect(find.text('需先开启上方「时间轴滚轮缩放与右键拖拽」'), findsOneWidget);
  });

  testWidgets(
    'wraps cleanly at narrow width & 2x text scale and shows tray warning',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final NoopDesktopLifecycleService lifecycle = NoopDesktopLifecycleService(
        isDesktopSupported: true,
        isTrayActive: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.crispLight(),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: DesktopStatusPanel(
                lifecycle: lifecycle,
                windowCloseBehavior: WindowCloseBehavior.hideToTray,
                onWindowCloseBehaviorChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.byKey(_closeSelectorKey)).dy,
        greaterThan(tester.getBottomLeft(find.text('关闭窗口时')).dy),
      );
      expect(find.text('托盘不可用时，关闭窗口可选择退出或取消。'), findsOneWidget);
      expect(find.textContaining('托盘不可用 ·'), findsNothing);
    },
  );
}
