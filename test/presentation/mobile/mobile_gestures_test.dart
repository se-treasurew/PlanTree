import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

void main() {
  Finder key(String value) => find.byKey(ValueKey<String>(value));

  Future<({LocalTaskRepository tasks, LocalSettingsRepository settings})> pump(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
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
    final LocalTaskRepository tasks = LocalTaskRepository(db);
    final LocalSettingsRepository settings = LocalSettingsRepository(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(settings),
          localClockProvider.overrideWithValue(() => DateTime(2026, 12, 2)),
        ],
        child: MaterialApp(
          theme: AppTheme.crispLight(),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const MobileWorkspace(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (tasks: tasks, settings: settings);
  }

  testWidgets(
    'horizontal swipes shift periods without changing calendar scale',
    (WidgetTester tester) async {
      final data = await pump(tester);
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(MobileWorkspace)),
        listen: false,
      );
      Finder day(String value) =>
          find.byKey(PageStorageKey<String>('mobile_day_$value'));

      await tester.drag(key('mobile_period_picker'), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));

      await tester.drag(day('2026-12-02'), const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(container.read(shellNavigationProvider), AppSection.day);
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 1));

      await tester.drag(day('2026-12-01'), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));
      await tester.drag(day('2026-12-02'), const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));
      expect(container.read(shellNavigationProvider), AppSection.day);

      await tester.tap(key('mobile_scale_week'));
      await tester.pumpAndSettle();
      expect(container.read(shellNavigationProvider), AppSection.week);
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));
      final Finder week49 = find.byKey(
        const PageStorageKey<String>('mobile_week_2026-W49'),
      );
      await tester.drag(week49, const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 10));
      expect(container.read(shellNavigationProvider), AppSection.week);

      final Finder week50 = find.byKey(
        const PageStorageKey<String>('mobile_week_2026-W50'),
      );
      await tester.drag(week50, const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 10));

      await tester.tap(key('mobile_scale_month'));
      await tester.pumpAndSettle();
      final Finder december = find.byKey(
        const PageStorageKey<String>('mobile_month_2026-12'),
      );
      await tester.drag(december, const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(container.read(shellNavigationProvider), AppSection.month);
      expect(container.read(selectedDateProvider), DateTime(2027, 1, 10));

      await tester.tap(key('mobile_nav_tree'));
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_nav_calendar'));
      await tester.pumpAndSettle();
      expect(container.read(shellNavigationProvider), AppSection.month);
      expect(container.read(selectedDateProvider), DateTime(2027, 1, 10));
      await tester.tap(key('mobile_previous_period'));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 10));

      await tester.tap(key('mobile_nav_settings'));
      await tester.pumpAndSettle();
      await data.settings.setViewEnabled(Granularity.month, false);
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_nav_calendar'));
      await tester.pumpAndSettle();
      expect(container.read(shellNavigationProvider), AppSection.day);
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 10));
      expect(key('mobile_scale_month'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('drags follow finger, rebound, and transition with direction', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(MobileWorkspace)),
      listen: false,
    );
    final Finder day = find.byKey(
      const PageStorageKey<String>('mobile_day_2026-12-02'),
    );
    final Finder area = key('mobile_calendar_swipe_area');

    double swipeOffset() {
      final Transform transform = tester.widget<Transform>(
        find.descendant(of: area, matching: find.byType(Transform)).first,
      );
      return transform.transform.getTranslation().x;
    }

    final TestGesture rebound = await tester.startGesture(
      tester.getCenter(day),
    );
    await rebound.moveBy(const Offset(-30, 0));
    await tester.pump();
    expect(swipeOffset(), lessThan(0));
    await tester.pump(const Duration(milliseconds: 200));
    await rebound.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(container.read(shellNavigationProvider), AppSection.day);
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));
    expect(swipeOffset().abs(), lessThan(30));
    await tester.pumpAndSettle();
    expect(swipeOffset(), 0);
    expect(day, findsOneWidget);

    final Offset headerOrigin = tester.getTopLeft(key('mobile_period_picker'));
    await tester.drag(day, const Offset(-120, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(container.read(shellNavigationProvider), AppSection.day);
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));
    expect(day, findsOneWidget);
    expect(tester.getTopLeft(key('mobile_period_picker')), headerOrigin);
    await tester.pumpAndSettle();
    expect(day, findsNothing);
    expect(
      find.byKey(const PageStorageKey<String>('mobile_day_2026-12-03')),
      findsOneWidget,
    );
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('long press and visible more button open the same task actions', (
    WidgetTester tester,
  ) async {
    final data = await pump(tester);
    final TaskItem task = await data.tasks.createTask(
      const CreateTaskInput(
        title: '触屏任务',
        granularity: Granularity.day,
        periodKey: '2026-12-02',
      ),
    );
    await tester.pumpAndSettle();
    final Finder taskTitle = key('mobile_task_edit_${task.id}');
    final Finder menu = key('mobile_task_menu_${task.id}');
    expect(tester.getSize(menu).shortestSide, greaterThanOrEqualTo(48));
    expect(tester.getSize(taskTitle).height, greaterThanOrEqualTo(48));

    await tester.longPress(taskTitle);
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);
    expect(key('editor_title_input'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
