import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Checkbox;
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/desktop_lifecycle_service.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/shell/nav_rail_bar.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';

class _TestDesktopLifecycle extends NoopDesktopLifecycleService {
  _TestDesktopLifecycle({super.isTrayActive = true})
    : super(isDesktopSupported: true);

  Future<void> Function()? _closeHandler;
  int ensureTrayReadyCount = 0;
  int showCount = 0;
  int hideCount = 0;
  int exitCount = 0;
  Future<void> Function()? beforeAction;

  @override
  Future<void> ensureTrayReady() async {
    ensureTrayReadyCount++;
  }

  @override
  Future<void> setCloseRequestHandler(Future<void> Function()? handler) async {
    _closeHandler = handler;
  }

  Future<void> requestClose() => _closeHandler!();

  @override
  Future<void> showAndFocusWindow() async {
    showCount++;
  }

  @override
  Future<void> hideToTray() async {
    await beforeAction?.call();
    hideCount++;
  }

  @override
  Future<void> exitApplication() async {
    await beforeAction?.call();
    exitCount++;
  }
}

class _ControlledSettingsRepository extends LocalSettingsRepository {
  _ControlledSettingsRepository(super.db);

  bool failSave = false;
  Completer<void>? saveGate;
  int saveCount = 0;

  @override
  Future<AppSettings> setWindowCloseBehavior(
    WindowCloseBehavior behavior,
  ) async {
    saveCount++;
    await saveGate?.future;
    if (failSave) {
      throw StateError('Cannot persist the close preference.');
    }
    return super.setWindowCloseBehavior(behavior);
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<AppDatabase> pumpShell(
    WidgetTester tester, {
    Size viewportSize = const Size(1200, 780),
    DesktopLifecycleService? lifecycle,
    LocalSettingsRepository Function(AppDatabase)? settingsFactory,
  }) async {
    tester.view.physicalSize = viewportSize;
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
    final planning = LocalPlanningRepository(
      db,
      clock: () => DateTime(2026, 11, 30, 9, 0),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            lifecycle ?? NoopDesktopLifecycleService(),
          ),
          taskRepositoryProvider.overrideWithValue(LocalTaskRepository(db)),
          planningRepositoryProvider.overrideWithValue(planning),
          settingsRepositoryProvider.overrideWithValue(
            settingsFactory?.call(db) ?? LocalSettingsRepository(db),
          ),
          localClockProvider.overrideWithValue(
            () => DateTime(2026, 11, 30, 9, 0),
          ),
        ],
        child: const PlanTreeApp(),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  String workspaceTitle(WidgetTester tester) {
    return tester
        .widget<Text>(find.byKey(const ValueKey<String>('workspace_title')))
        .data!;
  }

  testWidgets('launches on Day view by default with 60px narrow rail', (
    WidgetTester tester,
  ) async {
    await pumpShell(tester);

    expect(workspaceTitle(tester), '2026年11月30日 · 周一');
    final Size railSize = tester.getSize(find.byType(NavRailBar));
    expect(railSize.width, 60.0);
  });

  testWidgets('switches across all six real workspace sections via left rail', (
    WidgetTester tester,
  ) async {
    await pumpShell(tester);

    await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
    await tester.pumpAndSettle();
    expect(workspaceTitle(tester), '2026-W49 · 11/30–12/06');

    await tester.tap(find.byKey(const ValueKey<String>('nav_month')));
    await tester.pumpAndSettle();
    expect(workspaceTitle(tester), '2026年11月');

    await tester.tap(find.byKey(const ValueKey<String>('nav_year')));
    await tester.pumpAndSettle();
    expect(workspaceTitle(tester), '2026年');

    await tester.tap(find.byKey(const ValueKey<String>('nav_tree')));
    await tester.pumpAndSettle();
    expect(find.byType(PreviewWorkspace), findsOneWidget);
    expect(find.text('按目标'), findsOneWidget);
    expect(find.text('按时间'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
    await tester.pumpAndSettle();
    expect(workspaceTitle(tester), '设置');

    await tester.tap(find.byKey(const ValueKey<String>('nav_day')));
    await tester.pumpAndSettle();
    expect(workspaceTitle(tester), '2026年11月30日 · 周一');
  });

  testWidgets(
    'handles Alt+Arrow and Ctrl+T shortcuts across multi-scale views',
    (WidgetTester tester) async {
      await pumpShell(tester);

      await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
      await tester.pumpAndSettle();
      expect(workspaceTitle(tester), '2026-W49 · 11/30–12/06');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(workspaceTitle(tester), '2026-W50 · 12/07–12/13');

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyT);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyT);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(workspaceTitle(tester), '2026-W49 · 11/30–12/06');
    },
  );

  testWidgets('renders all six sections without overflow at 900x620', (
    WidgetTester tester,
  ) async {
    await pumpShell(tester, viewportSize: const Size(900, 620));
    expect(tester.takeException(), isNull);

    for (final String navKey in const <String>[
      'nav_week',
      'nav_month',
      'nav_year',
      'nav_tree',
      'nav_settings',
      'nav_day',
    ]) {
      await tester.tap(find.byKey(ValueKey<String>(navKey)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Overflow in $navKey');
    }
  });

  testWidgets('window close asks once, cancels with Esc, and hides on choice', (
    WidgetTester tester,
  ) async {
    final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle();
    final AppDatabase db = await pumpShell(tester, lifecycle: lifecycle);
    final Finder dialog = find.byKey(
      const ValueKey<String>('window_close_dialog'),
    );

    final Future<void> first = lifecycle.requestClose();
    await tester.pumpAndSettle();
    await lifecycle.requestClose();
    expect(lifecycle.showCount, 1);
    expect(dialog, findsOneWidget);
    expect(find.text('后续不再询问'), findsOneWidget);
    expect(
      tester
          .widget<Checkbox>(
            find.byKey(const ValueKey<String>('window_close_remember')),
          )
          .value,
      isFalse,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    await first;
    expect(lifecycle.hideCount, 0);
    expect(lifecycle.exitCount, 0);

    final Future<void> second = lifecycle.requestClose();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('window_close_hide')));
    await tester.pumpAndSettle();
    await second;
    expect(lifecycle.hideCount, 1);
    expect(lifecycle.exitCount, 0);
    expect(
      (await LocalSettingsRepository(db).getSettings()).windowCloseBehavior,
      WindowCloseBehavior.ask,
    );
  });

  testWidgets('window close uses the latest saved automatic behavior', (
    WidgetTester tester,
  ) async {
    final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle();
    final AppDatabase db = await pumpShell(tester, lifecycle: lifecycle);
    final LocalSettingsRepository settings = LocalSettingsRepository(db);
    final Finder dialog = find.byKey(
      const ValueKey<String>('window_close_dialog'),
    );

    await settings.setWindowCloseBehavior(WindowCloseBehavior.hideToTray);
    await lifecycle.requestClose();
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(lifecycle.hideCount, 1);
    expect(lifecycle.exitCount, 0);

    await settings.setWindowCloseBehavior(WindowCloseBehavior.exit);
    await lifecycle.requestClose();
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(lifecycle.showCount, 0);
    expect(lifecycle.hideCount, 1);
    expect(lifecycle.exitCount, 1);
  });

  testWidgets('saved hide mode asks for explicit exit if tray is unavailable', (
    WidgetTester tester,
  ) async {
    final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle(
      isTrayActive: false,
    );
    final AppDatabase db = await pumpShell(tester, lifecycle: lifecycle);
    await LocalSettingsRepository(db)
        .setWindowCloseBehavior(WindowCloseBehavior.hideToTray);

    final Future<void> request = lifecycle.requestClose();
    await tester.pumpAndSettle();
    expect(find.textContaining('系统托盘不可用'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('window_close_hide')),
      findsNothing,
    );
    expect(lifecycle.exitCount, 0);

    await tester.tap(find.byKey(const ValueKey<String>('window_close_exit')));
    await tester.pumpAndSettle();
    await request;
    expect(lifecycle.hideCount, 0);
    expect(lifecycle.exitCount, 1);
  });

  for (final WindowCloseBehavior behavior in <WindowCloseBehavior>[
    WindowCloseBehavior.hideToTray,
    WindowCloseBehavior.exit,
  ]) {
    testWidgets('remembers $behavior before acting and skips future prompts', (
      WidgetTester tester,
    ) async {
      final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle();
      final AppDatabase db = await pumpShell(tester, lifecycle: lifecycle);
      final LocalSettingsRepository settings = LocalSettingsRepository(db);
      final Finder dialog = find.byKey(
        const ValueKey<String>('window_close_dialog'),
      );
      final List<WindowCloseBehavior> preferencesAtAction =
          <WindowCloseBehavior>[];
      lifecycle.beforeAction = () async {
        preferencesAtAction.add(
          (await settings.getSettings()).windowCloseBehavior,
        );
      };

      final Future<void> first = lifecycle.requestClose();
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('window_close_remember')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          ValueKey<String>(
            behavior == WindowCloseBehavior.hideToTray
                ? 'window_close_hide'
                : 'window_close_exit',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await first;

      expect(dialog, findsNothing);
      expect((await settings.getSettings()).windowCloseBehavior, behavior);
      expect(preferencesAtAction, <WindowCloseBehavior>[behavior]);
      expect(
        lifecycle.hideCount,
        behavior == WindowCloseBehavior.hideToTray ? 1 : 0,
      );
      expect(lifecycle.exitCount, behavior == WindowCloseBehavior.exit ? 1 : 0);

      await lifecycle.requestClose();
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(preferencesAtAction, <WindowCloseBehavior>[behavior, behavior]);
      expect(
        lifecycle.hideCount,
        behavior == WindowCloseBehavior.hideToTray ? 2 : 0,
      );
      expect(lifecycle.exitCount, behavior == WindowCloseBehavior.exit ? 2 : 0);
    });
  }

  for (final bool useEscape in <bool>[false, true]) {
    testWidgets(
      'checked remember choice is not saved on ${useEscape ? 'Escape' : 'cancel'}',
      (WidgetTester tester) async {
        final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle();
        late _ControlledSettingsRepository settings;
        await pumpShell(
          tester,
          lifecycle: lifecycle,
          settingsFactory: (AppDatabase db) =>
              settings = _ControlledSettingsRepository(db),
        );
        final Finder remember = find.byKey(
          const ValueKey<String>('window_close_remember'),
        );

        final Future<void> first = lifecycle.requestClose();
        await tester.pumpAndSettle();
        await tester.tap(remember);
        await tester.pumpAndSettle();
        expect(tester.widget<Checkbox>(remember).value, isTrue);
        if (useEscape) {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        } else {
          await tester.tap(
            find.byKey(const ValueKey<String>('window_close_cancel')),
          );
        }
        await tester.pumpAndSettle();
        await first;

        expect(settings.saveCount, 0);
        expect(
          (await settings.getSettings()).windowCloseBehavior,
          WindowCloseBehavior.ask,
        );
        expect(lifecycle.hideCount, 0);
        expect(lifecycle.exitCount, 0);

        final Future<void> second = lifecycle.requestClose();
        await tester.pumpAndSettle();
        expect(tester.widget<Checkbox>(remember).value, isFalse);
        await tester.tap(
          find.byKey(const ValueKey<String>('window_close_cancel')),
        );
        await tester.pumpAndSettle();
        await second;
      },
    );
  }

  testWidgets(
    'failed preference save keeps dialog open for a one-time action',
    (WidgetTester tester) async {
      final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle();
      late _ControlledSettingsRepository settings;
      await pumpShell(
        tester,
        lifecycle: lifecycle,
        settingsFactory: (AppDatabase db) =>
            settings = _ControlledSettingsRepository(db)..failSave = true,
      );
      final Finder dialog = find.byKey(
        const ValueKey<String>('window_close_dialog'),
      );
      final Finder remember = find.byKey(
        const ValueKey<String>('window_close_remember'),
      );
      final Finder exitButton = find.byKey(
        const ValueKey<String>('window_close_exit'),
      );

      final Future<void> request = lifecycle.requestClose();
      await tester.pumpAndSettle();
      await tester.tap(remember);
      await tester.pumpAndSettle();
      await tester.tap(exitButton);
      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(find.text('未能保存关闭设置，请重试或取消勾选后仅执行本次操作。'), findsOneWidget);
      expect(tester.widget<Checkbox>(remember).value, isTrue);
      expect(settings.saveCount, 1);
      expect(lifecycle.hideCount, 0);
      expect(lifecycle.exitCount, 0);
      expect(
        (await settings.getSettings()).windowCloseBehavior,
        WindowCloseBehavior.ask,
      );

      await tester.tap(remember);
      await tester.pumpAndSettle();
      await tester.tap(exitButton);
      await tester.pumpAndSettle();
      await request;
      expect(dialog, findsNothing);
      expect(settings.saveCount, 1);
      expect(lifecycle.exitCount, 1);
      expect(lifecycle.hideCount, 0);
      expect(
        (await settings.getSettings()).windowCloseBehavior,
        WindowCloseBehavior.ask,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pending save blocks duplicate actions and dialog dismissal', (
    WidgetTester tester,
  ) async {
    final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle();
    final Completer<void> saveGate = Completer<void>();
    late _ControlledSettingsRepository settings;
    await pumpShell(
      tester,
      lifecycle: lifecycle,
      settingsFactory: (AppDatabase db) =>
          settings = _ControlledSettingsRepository(db)..saveGate = saveGate,
    );
    addTearDown(() {
      if (!saveGate.isCompleted) {
        saveGate.complete();
      }
    });
    final Finder dialog = find.byKey(
      const ValueKey<String>('window_close_dialog'),
    );
    final Finder remember = find.byKey(
      const ValueKey<String>('window_close_remember'),
    );
    final Finder hideButton = find.byKey(
      const ValueKey<String>('window_close_hide'),
    );

    final Future<void> request = lifecycle.requestClose();
    await tester.pumpAndSettle();
    await tester.tap(remember);
    await tester.pumpAndSettle();
    await tester.tap(hideButton);
    await tester.pump();
    expect(settings.saveCount, 1);
    expect(tester.widget<Checkbox>(remember).onChanged, isNull);

    await tester.tap(hideButton);
    await tester.tap(find.byKey(const ValueKey<String>('window_close_cancel')));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(8, 8));
    await lifecycle.requestClose();
    await tester.pump(const Duration(milliseconds: 300));
    expect(dialog, findsOneWidget);
    expect(settings.saveCount, 1);
    expect(lifecycle.hideCount, 0);
    expect(lifecycle.exitCount, 0);

    saveGate.complete();
    await tester.pumpAndSettle();
    await request;
    expect(dialog, findsNothing);
    expect(settings.saveCount, 1);
    expect(lifecycle.hideCount, 1);
    expect(lifecycle.exitCount, 0);
    expect(
      (await settings.getSettings()).windowCloseBehavior,
      WindowCloseBehavior.hideToTray,
    );
  });

  testWidgets('remembers explicit exit when the system tray is unavailable', (
    WidgetTester tester,
  ) async {
    final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle(
      isTrayActive: false,
    );
    final AppDatabase db = await pumpShell(tester, lifecycle: lifecycle);
    final LocalSettingsRepository settings = LocalSettingsRepository(db);
    await settings.setWindowCloseBehavior(WindowCloseBehavior.hideToTray);

    final Future<void> request = lifecycle.requestClose();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('window_close_hide')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('window_close_remember')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('window_close_exit')));
    await tester.pumpAndSettle();
    await request;

    expect(lifecycle.exitCount, 1);
    expect(lifecycle.hideCount, 0);
    expect(
      (await settings.getSettings()).windowCloseBehavior,
      WindowCloseBehavior.exit,
    );

    await lifecycle.requestClose();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('window_close_dialog')),
      findsNothing,
    );
    expect(lifecycle.ensureTrayReadyCount, greaterThanOrEqualTo(2));
    expect(lifecycle.exitCount, 2);
  });

  testWidgets(
    'disposing ProviderContainer before database.close prevents paused-stream exit deadlock',
    (WidgetTester tester) async {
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
      final _TestDesktopLifecycle lifecycle = _TestDesktopLifecycle();
      final ProviderContainer container = ProviderContainer(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(lifecycle),
          taskRepositoryProvider.overrideWithValue(LocalTaskRepository(db)),
          settingsRepositoryProvider.overrideWithValue(
            LocalSettingsRepository(db),
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const PlanTreeApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch from Day View to Settings View so Riverpod 3 pauses Day View's
      // StreamProvider subscriptions (selectedDayTasksProvider / overdue).
      await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
      await tester.pumpAndSettle();

      // Exact production exit order while the widget tree is still mounted:
      // disposing the container cancels all paused/active subscriptions first
      // so db.close() completes immediately without hanging.
      final Stopwatch sw = Stopwatch()..start();
      container.dispose();
      await db.close().timeout(const Duration(milliseconds: 500));
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(500));
      expect(tester.takeException(), isNull);
    },
  );
}
