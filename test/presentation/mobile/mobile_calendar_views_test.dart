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
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/mobile/mobile_period_details.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

Finder _key(String id) => find.byKey(ValueKey(id));

Future<void> _tap(WidgetTester tester, String id) async {
  final button = _key(id);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  expect(button.hitTestable(), findsOneWidget);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<
  ({
    ProviderContainer container,
    LocalTaskRepository tasks,
    LocalSettingsRepository settings,
  })
>
_pump(
  WidgetTester tester, {
  Size size = const Size(390, 810),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  final tasks = LocalTaskRepository(db);
  final settings = LocalSettingsRepository(db);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
  });
  for (final input in [
    const CreateTaskInput(
      title: '交付工作总结',
      granularity: Granularity.week,
      periodKey: '2026-W53',
      color: TaskColor.green,
    ),
    const CreateTaskInput(
      title: '讨论下周的任务',
      granularity: Granularity.week,
      periodKey: '2026-W53',
    ),
    const CreateTaskInput(
      title: '年度复盘与计划',
      granularity: Granularity.year,
      periodKey: '2026',
    ),
    const CreateTaskInput(
      title: '准备迁移',
      granularity: Granularity.month,
      periodKey: '2026-12',
    ),
    const CreateTaskInput(
      title: '工作清单',
      granularity: Granularity.day,
      periodKey: '2026-12-30',
    ),
    const CreateTaskInput(
      title: '下午复盘',
      granularity: Granularity.day,
      periodKey: '2026-12-31',
      startMinute: 840,
      endMinute: 900,
      color: TaskColor.orange,
    ),
    const CreateTaskInput(
      title: '上午沟通',
      granularity: Granularity.day,
      periodKey: '2026-12-31',
      startMinute: 540,
      endMinute: 570,
      color: TaskColor.blue,
    ),
    const CreateTaskInput(
      title: '未定时间',
      granularity: Granularity.day,
      periodKey: '2026-12-31',
    ),
    const CreateTaskInput(
      title: '新年计划',
      granularity: Granularity.day,
      periodKey: '2027-01-01',
    ),
  ]) {
    await tasks.createTask(input);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        taskRepositoryProvider.overrideWithValue(tasks),
        settingsRepositoryProvider.overrideWithValue(settings),
        localClockProvider.overrideWithValue(() => DateTime(2026, 12, 30)),
      ],
      child: MaterialApp(
        theme: AppTheme.crispLight(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const MobileWorkspace(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(MobileWorkspace)),
    listen: false,
  );
  return (container: container, tasks: tasks, settings: settings);
}

void main() {
  testWidgets(
    'goal menu creates a linked child for the selected calendar date',
    (tester) async {
      final data = await _pump(tester);
      await _tap(tester, 'mobile_scale_week');
      await _tap(tester, 'mobile_period_2026-12-31');
      await _tap(tester, 'mobile_calendar_goals');
      final parent = data.container
          .read(allLiveTasksProvider)
          .requireValue
          .singleWhere((t) => t.title == '交付工作总结');
      await _tap(tester, 'mobile_task_menu_${parent.id}');
      await _tap(tester, 'mobile_task_action_add_child');
      await tester.enterText(_key('editor_title_input'), '准备复盘数据');
      await _tap(tester, 'editor_save_button');
      final child = data.container
          .read(allLiveTasksProvider)
          .requireValue
          .singleWhere((t) => t.title == '准备复盘数据');
      expect(child.parentId, parent.id);
      expect(child.granularity, Granularity.day);
      expect(child.periodKey, '2026-12-31');
      expect(find.text('准备复盘数据'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'week date selection keeps the agenda and goals on the same ISO week',
    (tester) async {
      final data = await _pump(tester);
      await _tap(tester, 'mobile_scale_week');
      expect(find.text('交付工作总结'), findsOneWidget);
      expect(find.text('讨论下周的任务'), findsNothing);
      await _tap(tester, 'mobile_calendar_goals');
      expect(find.text('讨论下周的任务'), findsOneWidget);
      final monday = _key('mobile_period_2026-12-28');
      final sunday = _key('mobile_period_2027-01-03');
      expect(tester.getTopLeft(monday).dy, tester.getTopLeft(sunday).dy);
      expect(tester.getSize(monday).width, greaterThanOrEqualTo(48));
      await tester.tap(_key('mobile_period_2026-12-31'));
      await tester.pump();
      expect(monday, findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('工作清单'), findsNothing);
      expect(find.text('讨论下周的任务'), findsOneWidget);
      expect(data.container.read(shellNavigationProvider), AppSection.week);
      expect(
        tester.getTopLeft(find.text('上午沟通')).dy,
        lessThan(tester.getTopLeft(find.text('下午复盘')).dy),
      );
      await _tap(tester, 'mobile_period_2027-01-01');
      expect(find.text('新年计划'), findsOneWidget);
      await _tap(tester, 'mobile_agenda_open');
      expect(data.container.read(shellNavigationProvider), AppSection.day);
      expect(data.container.read(selectedDateProvider), DateTime(2027, 1, 1));
      expect(find.text('新年计划'), findsOneWidget);
    },
  );

  testWidgets('month separates today from selection at double text scale', (
    tester,
  ) async {
    await _pump(tester, size: const Size(320, 680), scale: 2);
    await _tap(tester, 'mobile_scale_month');
    final today = _key('mobile_period_2026-12-30');
    final tomorrow = _key('mobile_period_2026-12-31');
    Semantics cell(Finder day) => tester.widget<Semantics>(
      find.ancestor(of: day, matching: find.byType(Semantics)).first,
    );
    await tester.ensureVisible(today);
    await tester.pumpAndSettle();
    expect(cell(today).properties.selected, isTrue);
    await _tap(tester, 'mobile_period_2026-12-31');
    await tester.tap(find.byTooltip('关闭周期详情'));
    await tester.pumpAndSettle();
    expect(cell(today).properties.selected, isFalse);
    expect(tester.getSemantics(today).label, contains('今天'));
    expect(cell(tomorrow).properties.selected, isTrue);
    expect(tester.getSemantics(tomorrow).label, isNot(contains('今天')));
    expect(tester.getSize(today), tester.getSize(tomorrow));
    expect(tester.getSize(today).width, closeTo(320 / 7, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'month sheet tracks selected day, reacts to changes and navigates to enabled scales',
    (tester) async {
      final data = await _pump(tester);
      await _tap(tester, 'mobile_scale_month');
      final first = _key('mobile_period_2026-12-01');
      final next = _key('mobile_period_2026-12-08');
      expect(tester.getCenter(first).dx, tester.getCenter(next).dx);
      expect(find.text('+1'), findsOneWidget);
      await _tap(tester, 'mobile_period_2026-12-31');
      expect(find.byType(MobilePeriodDetails), findsOneWidget);
      expect(data.container.read(selectedDateProvider), DateTime(2026, 12, 31));
      expect(
        tester.getTopLeft(find.text('上午沟通')).dy,
        lessThan(tester.getTopLeft(find.text('下午复盘')).dy),
      );
      await _tap(tester, 'mobile_agenda_add');
      await tester.enterText(_key('editor_title_input'), '月历新建');
      await _tap(tester, 'editor_save_button');
      final saved = data.container
          .read(allLiveTasksProvider)
          .requireValue
          .singleWhere((t) => t.title == '月历新建');
      expect(saved.periodKey, '2026-12-31');
      expect(saved.granularity, Granularity.day);
      expect(find.text('月历新建'), findsOneWidget);
      await _tap(tester, 'mobile_agenda_open');
      expect(find.byType(MobilePeriodDetails), findsNothing);
      expect(data.container.read(shellNavigationProvider), AppSection.week);
      expect(find.text('月历新建'), findsOneWidget);
    },
  );

  testWidgets(
    'year falls back through enabled views then offers hidden month details',
    (tester) async {
      final data = await _pump(tester);
      await _tap(tester, 'mobile_scale_year');
      await _tap(tester, 'mobile_period_2026-12');
      expect(data.container.read(shellNavigationProvider), AppSection.month);
      await _tap(tester, 'mobile_scale_year');
      await data.settings.setViewEnabled(Granularity.month, false);
      await tester.pumpAndSettle();
      await _tap(tester, 'mobile_period_2026-12');
      expect(data.container.read(shellNavigationProvider), AppSection.week);
      expect(data.container.read(selectedDateProvider), DateTime(2026, 12, 1));
      await _tap(tester, 'mobile_scale_year');
      await data.settings.setViewEnabled(Granularity.week, false);
      await data.settings.setViewEnabled(Granularity.day, false);
      await tester.pumpAndSettle();
      await _tap(tester, 'mobile_period_2026-12');
      expect(find.byType(MobilePeriodDetails), findsOneWidget);
      expect(find.text('准备迁移'), findsOneWidget);
      expect(_key('mobile_agenda_open'), findsNothing);
      expect(data.container.read(shellNavigationProvider), AppSection.year);
      expect(tester.takeException(), isNull);
    },
  );

  for (final (w, h, scale, columns) in [
    (320, 640, 1.5, 3),
    (360, 740, 1.0, 4),
    (390, 844, 1.5, 3),
    (720, 360, 1.0, 4),
  ]) {
    testWidgets('adaptive calendars and detail at $w × $h, text $scale', (
      tester,
    ) async {
      final data = await _pump(
        tester,
        size: Size(w.toDouble(), h.toDouble()),
        scale: scale,
      );
      await _tap(tester, 'mobile_scale_year');
      final january = _key('mobile_period_2026-01');
      final secondRow = _key('mobile_period_2026-0${columns + 1}');
      expect(
        tester.getCenter(january).dx,
        closeTo(tester.getCenter(secondRow).dx, 0.01),
      );
      expect(
        tester.getCenter(january).dy,
        lessThan(tester.getCenter(secondRow).dy),
      );
      expect(_key('mobile_period_2026-12'), findsOneWidget);
      await _tap(tester, 'mobile_scale_month');
      final last = _key('mobile_period_2026-12-31');
      expect(tester.getSize(last).height, greaterThanOrEqualTo(48));
      await _tap(tester, 'mobile_period_2026-12-31');
      expect(find.byType(MobilePeriodDetails), findsOneWidget);
      expect(find.text('上午沟通'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭周期详情'));
      await tester.pumpAndSettle();
      expect(data.container.read(selectedDateProvider), DateTime(2026, 12, 31));
      await _tap(tester, 'mobile_scale_week');
      await _tap(tester, 'mobile_period_2027-01-02');
      expect(find.text('当天暂无任务'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
