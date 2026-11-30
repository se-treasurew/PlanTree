import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/shell/nav_rail_bar.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<AppDatabase> pumpShell(
    WidgetTester tester, {
    Size viewportSize = const Size(1200, 780),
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            NoopDesktopLifecycleService(),
          ),
          taskRepositoryProvider.overrideWithValue(LocalTaskRepository(db)),
          settingsRepositoryProvider.overrideWithValue(
            LocalSettingsRepository(db),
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
    expect(workspaceTitle(tester), '目标树总览');

    await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
    await tester.pumpAndSettle();
    expect(workspaceTitle(tester), '设置');

    await tester.tap(find.byKey(const ValueKey<String>('nav_day')));
    await tester.pumpAndSettle();
    expect(workspaceTitle(tester), '2026年11月30日 · 周一');
  });

  testWidgets('handles Alt+Arrow and Ctrl+T shortcuts across multi-scale views',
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
  });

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
}
