import 'dart:ui' show PointerDeviceKind;

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/core/theme/app_tokens.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/views/day/timeline_task_card.dart';
import 'package:plantree/presentation/widgets/defer_badge.dart';

void _testWindowsWidgets(
  String description,
  Future<void> Function(WidgetTester tester) callback,
) {
  testWidgets(
    description,
    callback,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<({AppDatabase db, LocalTaskRepository repo})> pumpDayApp(
    WidgetTester tester, {
    DateTime? now,
    Future<void> Function(LocalTaskRepository repo)? seed,
  }) async {
    tester.view.physicalSize = const Size(1200, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final DateTime fixedNow = now ?? DateTime(2026, 11, 30, 9, 0);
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
    final LocalTaskRepository taskRepo = LocalTaskRepository(
      db,
      clockUtc: () => fixedNow.toUtc(),
    );
    final LocalSettingsRepository settingsRepo = LocalSettingsRepository(db);

    if (seed != null) {
      await seed(taskRepo);
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            NoopDesktopLifecycleService(),
          ),
          taskRepositoryProvider.overrideWithValue(taskRepo),
          settingsRepositoryProvider.overrideWithValue(settingsRepo),
          localClockProvider.overrideWithValue(() => fixedNow),
        ],
        child: const PlanTreeApp(),
      ),
    );
    await tester.pumpAndSettle();
    return (db: db, repo: taskRepo);
  }

  _testWindowsWidgets(
    'keeps date navigation positions fixed across current-status pill and return button states',
    (WidgetTester tester) async {
      await pumpDayApp(tester);

      const List<String> controlKeys = <String>[
        'nav_prev_period',
        'nav_today_period',
        'nav_next_period',
      ];
      final Map<String, Rect> initialRects = <String, Rect>{
        for (final String key in controlKeys)
          key: tester.getRect(find.byKey(ValueKey<String>(key))),
      };
      // On today: calm status badge without undo arrow, sidebar says 本周/本月/本年.
      expect(find.byIcon(Icons.undo_rounded), findsNothing);
      expect(find.text('本周 · 2026-W49'), findsOneWidget);
      expect(find.text('本月 · 2026-11'), findsOneWidget);

      // Navigate to next day (2026-12-01, crosses month boundary): undo arrow appears
      // while `< / 今天 / >` stay pixel-identical, and month header switches to 该月.
      await tester.tap(find.byKey(const ValueKey<String>('nav_next_period')));
      await tester.pumpAndSettle();
      expect(find.text('2026年12月01日 · 周二'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
      expect(find.text('该月 · 2026-12'), findsOneWidget);
      for (final String controlKey in controlKeys) {
        expect(
          tester.getRect(find.byKey(ValueKey<String>(controlKey))),
          initialRects[controlKey],
        );
      }

      // Navigate back to 2026-11-29 (previous week).
      await tester.tap(find.byKey(const ValueKey<String>('nav_prev_period')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('nav_prev_period')));
      await tester.pumpAndSettle();
      expect(find.text('2026年11月29日 · 周日'), findsOneWidget);
      expect(find.text('该周 · 2026-W48'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);

      // Clicking return button jumps cleanly back to today and restores status pill.
      await tester.tap(find.byKey(const ValueKey<String>('nav_today_period')));
      await tester.pumpAndSettle();
      expect(find.text('2026年11月30日 · 周一'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsNothing);
      for (final String controlKey in controlKeys) {
        expect(
          tester.getRect(find.byKey(ValueKey<String>(controlKey))),
          initialRects[controlKey],
        );
      }
    },
  );

  _testWindowsWidgets(
    'resizes Day View three panes via draggable splitters, resets on double tap, and provides week range tooltip',
    (WidgetTester tester) async {
      await pumpDayApp(tester);

      // Week section header exposes hover tooltip with Monday–Sunday range.
      final Tooltip weekTooltip = tester.widget<Tooltip>(
        find.ancestor(
          of: find.text('本周 · 2026-W49'),
          matching: find.byType(Tooltip),
        ).first,
      );
      expect(weekTooltip.message, '2026-W49 · 11/30–12/06');

      final Finder sidebarFinder =
          find.byKey(const ValueKey<String>('day_reference_sidebar'));
      final Finder timelineFinder =
          find.byKey(const ValueKey<String>('day_timeline_pane'));
      final Finder sidebarDivider =
          find.byKey(const ValueKey<String>('day_sidebar_divider'));
      final Finder timelineDivider =
          find.byKey(const ValueKey<String>('day_timeline_divider'));

      final double initialSidebarW = tester.getSize(sidebarFinder).width;
      final double initialTimelineW = tester.getSize(timelineFinder).width;
      expect(initialSidebarW, closeTo(240.0, 0.5));

      // Drag left divider right by +80px -> sidebar grows to ~320px.
      await tester.drag(sidebarDivider, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebarFinder).width, closeTo(320.0, 2.0));

      // Double-tap left divider -> resets sidebar width back to 240px.
      final Offset sidebarDivCenter = tester.getCenter(sidebarDivider);
      await tester.tapAt(sidebarDivCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(sidebarDivCenter);
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebarFinder).width, closeTo(240.0, 0.5));

      // Drag center<->timeline divider left by -90px -> timeline grows by ~90px.
      await tester.drag(timelineDivider, const Offset(-90, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(timelineFinder).width,
        closeTo(initialTimelineW + 90.0, 3.0),
      );

      // Double-tap center<->timeline divider -> resets to 50/50 split.
      final Offset timelineDivCenter = tester.getCenter(timelineDivider);
      await tester.tapAt(timelineDivCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(timelineDivCenter);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(timelineFinder).width,
        closeTo(initialTimelineW, 1.0),
      );
      expect(tester.takeException(), isNull);
    },
  );

  _testWindowsWidgets('quick-adds, edits, copies to tomorrow, and navigates via mini calendar', (
    WidgetTester tester,
  ) async {
    final ({AppDatabase db, LocalTaskRepository repo}) env =
        await pumpDayApp(tester);

    // Quick-add a DAY task via Enter
    await tester.enterText(
      find.byKey(const ValueKey<String>('day_quick_add_input')),
      '完成架构评审',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('完成架构评审'), findsOneWidget);

    final List<TaskItem> todayTasks =
        await env.repo.getByPeriod(Granularity.day, '2026-11-30');
    expect(todayTasks, hasLength(1));
    final String taskId = todayTasks.single.id;

    // Toggle done
    await tester.tap(find.byKey(ValueKey<String>('task_check_$taskId')));
    await tester.pumpAndSettle();
    expect((await env.repo.getById(taskId))!.status, TaskStatus.done);

    // Open editor by tapping title; verify immutable granularity notice & edit title
    await tester.tap(find.text('完成架构评审'));
    await tester.pumpAndSettle();
    expect(find.text('日任务（创建后不可修改）'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey<String>('editor_title_input')),
      '完成架构评审 v2',
    );
    await tester.tap(find.byKey(const ValueKey<String>('editor_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('完成架构评审 v2'), findsOneWidget);

    // Three-dot button is hidden; right-click opens context menu directly
    expect(find.byKey(ValueKey<String>('task_menu_$taskId')), findsNothing);
    await tester.tap(
      find.byKey(ValueKey<String>('day_task_$taskId')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制至明天'));
    await tester.pumpAndSettle();

    // Navigate to tomorrow (2026-12-01) and verify copied task exists as TODO
    await tester.tap(find.byKey(const ValueKey<String>('nav_next_period')));
    await tester.pumpAndSettle();
    expect(find.text('2026年12月01日 · 周二'), findsOneWidget);
    expect(find.text('完成架构评审 v2'), findsOneWidget);

    final List<TaskItem> tomorrowTasks =
        await env.repo.getByPeriod(Granularity.day, '2026-12-01');
    expect(tomorrowTasks, hasLength(1));
    expect(tomorrowTasks.single.status, TaskStatus.todo);

    // Jump back to 2026-11-30 via mini calendar dialog
    await tester.tap(find.byKey(const ValueKey<String>('period_picker_trigger')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mini_cal_day_2026-11-30')));
    await tester.pumpAndSettle();
    expect(find.text('2026年11月30日 · 周一'), findsOneWidget);
  });

  _testWindowsWidgets('creates upper WEEK task, drags DAY task onto it, and safely detaches on parent delete', (
    WidgetTester tester,
  ) async {
    final ({AppDatabase db, LocalTaskRepository repo}) env =
        await pumpDayApp(tester);

    // Create a WEEK task directly from left reference bar
    await tester.tap(find.byKey(const ValueKey<String>('add_upper_week')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('editor_title_input')),
      '本周核心里程碑',
    );
    await tester.tap(find.byKey(const ValueKey<String>('editor_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('本周核心里程碑'), findsOneWidget);
    final TaskItem weekTask =
        (await env.repo.getByPeriod(Granularity.week, '2026-W49')).single;

    // Quick-add a DAY task
    await tester.enterText(
      find.byKey(const ValueKey<String>('day_quick_add_input')),
      '推进核心接口',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final TaskItem dayTask =
        (await env.repo.getByPeriod(Granularity.day, '2026-11-30')).single;

    // Drag DAY task onto WEEK task in left reference bar
    final Offset startPos = tester.getCenter(find.text('推进核心接口'));
    final Offset targetPos = tester.getCenter(
      find.byKey(ValueKey<String>('upper_drop_target_${weekTask.id}')),
    );
    final TestGesture drag = await tester.startGesture(startPos);
    await tester.pump();
    await drag.moveTo(targetPos);
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();

    final TaskItem linkedDay = (await env.repo.getById(dayTask.id))!;
    expect(linkedDay.parentId, weekTask.id);
    expect(find.textContaining('本周核心里程碑'), findsAtLeastNWidgets(2));

    // Hover over WEEK task to reveal delete button, then trigger safe delete
    final TestGesture hover = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
    );
    await hover.addPointer(location: targetPos);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(ValueKey<String>('delete_upper_${weekTask.id}')));
    await tester.pumpAndSettle();

    // Must explicitly warn about 1 surviving child before confirming
    expect(find.textContaining('该任务下挂载了 1 个存活子任务'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('confirm_delete_button')));
    await tester.pumpAndSettle();

    expect(await env.repo.getById(weekTask.id), isNull);
    final TaskItem detachedDay = (await env.repo.getById(dayTask.id))!;
    expect(detachedDay.parentId, isNull);
    expect(find.text('推进核心接口'), findsOneWidget);
  });

  _testWindowsWidgets('displays 3-day default overdue bar with progressive load-more, catch-up, and defer-today', (
    WidgetTester tester,
  ) async {
    late TaskItem d1;
    late TaskItem d3;
    late TaskItem d15;

    final ({AppDatabase db, LocalTaskRepository repo}) env = await pumpDayApp(
      tester,
      seed: (LocalTaskRepository repo) async {
        d1 = await repo.createTask(
          const CreateTaskInput(
            title: '逾期昨天',
            granularity: Granularity.day,
            periodKey: '2026-11-29',
          ),
        );
        d3 = await repo.createTask(
          const CreateTaskInput(
            title: '逾期3天前',
            granularity: Granularity.day,
            periodKey: '2026-11-27',
          ),
        );
        d15 = await repo.createTask(
          const CreateTaskInput(
            title: '逾期15天前',
            granularity: Granularity.day,
            periodKey: '2026-11-15',
          ),
        );
      },
    );

    // Collapsed by default with "2+" badge (2 within 3 days + 1 older)
    expect(find.byKey(const ValueKey<String>('overdue_bar_toggle')), findsOneWidget);
    expect(find.text('2+'), findsOneWidget);
    expect(find.text('逾期昨天'), findsNothing);
    expect(find.text('逾期15天前'), findsNothing);

    // Expand -> shows recent 3 days only + load-more button
    await tester.tap(find.byKey(const ValueKey<String>('overdue_bar_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('逾期昨天'), findsOneWidget);
    expect(find.text('逾期3天前'), findsOneWidget);
    expect(find.text('逾期15天前'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('overdue_load_more_button')),
      findsOneWidget,
    );

    // Click "查看更多" -> loads 15-days-ago task
    await tester.tap(
      find.byKey(const ValueKey<String>('overdue_load_more_button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('逾期15天前'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('overdue_load_more_button')),
      findsNothing,
    );

    // Catch-up complete d1 (keeps original period 2026-11-29, deferCount 0)
    await tester.tap(find.byKey(ValueKey<String>('overdue_done_${d1.id}')));
    await tester.pumpAndSettle();
    final TaskItem d1After = (await env.repo.getById(d1.id))!;
    expect(d1After.status, TaskStatus.done);
    expect(d1After.periodKey, '2026-11-29');
    expect(d1After.deferCount, 0);

    // Defer d3 to today -> appears in today's list with deferCount 1
    await tester.tap(
      find.byKey(ValueKey<String>('overdue_defer_today_${d3.id}')),
    );
    await tester.pumpAndSettle();
    final TaskItem d3After = (await env.repo.getById(d3.id))!;
    expect(d3After.periodKey, '2026-11-30');
    expect(d3After.originalPeriodKey, '2026-11-27');
    expect(d3After.deferCount, 1);
    expect(find.byKey(ValueKey<String>('day_task_${d3.id}')), findsOneWidget);

    // Confirm d15 still remains overdue
    expect((await env.repo.getById(d15.id))!.periodKey, '2026-11-15');
  });

  _testWindowsWidgets('toggles left reference bar and handles Alt+Arrow / Ctrl+T shortcuts', (
    WidgetTester tester,
  ) async {
    await pumpDayApp(tester);

    expect(
      find.byKey(const ValueKey<String>('day_reference_sidebar')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('toggle_reference_sidebar')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('day_reference_sidebar')),
      findsNothing,
    );

    // Alt+ArrowRight advances day; Ctrl+T returns to today
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(find.text('2026年12月01日 · 周二'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyT);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyT);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('2026年11月30日 · 周一'), findsOneWidget);
  });

  _testWindowsWidgets('independently collapses and expands Week, Month, and Year reference sections', (
    WidgetTester tester,
  ) async {
    await pumpDayApp(
      tester,
      seed: (LocalTaskRepository repo) async {
        await repo.createTask(
          const CreateTaskInput(
            title: '周参考目标A',
            granularity: Granularity.week,
            periodKey: '2026-W49',
          ),
        );
        await repo.createTask(
          const CreateTaskInput(
            title: '月参考目标B',
            granularity: Granularity.month,
            periodKey: '2026-11',
          ),
        );
        await repo.createTask(
          const CreateTaskInput(
            title: '年参考目标C',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
      },
    );

    expect(find.text('周参考目标A'), findsOneWidget);
    expect(find.text('月参考目标B'), findsOneWidget);
    expect(find.text('年参考目标C'), findsOneWidget);

    // Collapse Week section only -> hides Week task while Month & Year remain visible
    await tester.tap(find.byKey(const ValueKey<String>('toggle_upper_section_week')));
    await tester.pumpAndSettle();
    expect(find.text('周参考目标A'), findsNothing);
    expect(find.text('月参考目标B'), findsOneWidget);
    expect(find.text('年参考目标C'), findsOneWidget);

    // Collapse Month & Year independently too
    await tester.tap(find.byKey(const ValueKey<String>('toggle_upper_section_month')));
    await tester.tap(find.byKey(const ValueKey<String>('toggle_upper_section_year')));
    await tester.pumpAndSettle();
    expect(find.text('月参考目标B'), findsNothing);
    expect(find.text('年参考目标C'), findsNothing);

    // Clicking '+' on collapsed Week section auto-expands it and opens create dialog
    await tester.tap(find.byKey(const ValueKey<String>('add_upper_week')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('editor_title_input')), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('周参考目标A'), findsOneWidget);
  });

  _testWindowsWidgets(
    'day controls show focus without moving and support reverse traversal',
    (WidgetTester tester) async {
      await pumpDayApp(tester);
      tester.view.physicalSize = const Size(900, 620);
      await tester.pumpAndSettle();
      Finder control(String key) => find.byKey(ValueKey<String>(key));
      Finder ring(String key) => find.descendant(
        of: control(key),
        matching: find.byWidgetPredicate(
          (Widget w) =>
              w is DecoratedBox &&
              w.position == DecorationPosition.foreground &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border != null,
        ),
      );
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      final Rect origin = tester.getRect(control('toggle_reference_sidebar'));
      await press(LogicalKeyboardKey.tab);
      expect(ring('toggle_reference_sidebar'), findsOneWidget);
      expect(tester.getRect(control('toggle_reference_sidebar')), origin);
      await press(LogicalKeyboardKey.tab);
      expect(ring('period_picker_trigger'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await press(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(ring('toggle_reference_sidebar'), findsOneWidget);
      await press(LogicalKeyboardKey.space);
      expect(control('day_reference_sidebar'), findsNothing);
      await press(LogicalKeyboardKey.enter);
      expect(control('day_reference_sidebar'), findsOneWidget);
      await press(LogicalKeyboardKey.tab);
      await press(LogicalKeyboardKey.tab);
      expect(ring('nav_prev_period'), findsOneWidget);
      await press(LogicalKeyboardKey.tab);
      // The current day is an inert status pill.
      expect(ring('nav_next_period'), findsOneWidget);
      await press(LogicalKeyboardKey.enter);
      expect(find.text('2026年12月01日 · 周二'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await press(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(ring('nav_today_period'), findsOneWidget);
      await press(LogicalKeyboardKey.space);
      expect(find.text('2026年11月30日 · 周一'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await press(LogicalKeyboardKey.keyN);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      final TextField field = tester.widget(control('day_quick_add_input'));
      expect(field.focusNode!.hasFocus, isTrue);
      await tester.enterText(control('day_quick_add_input'), 'A B');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('A B'), findsOneWidget);
    },
  );

  _testWindowsWidgets(
    'day panes separate schedule, task color and deferral history at both widths',
    (WidgetTester tester) async {
      late TaskItem task;
      final env = await pumpDayApp(
        tester,
        seed: (LocalTaskRepository repo) async {
          final TaskItem original = await repo.createTask(
            const CreateTaskInput(
              title: '已顺延的评审',
              granularity: Granularity.day,
              periodKey: '2026-11-29',
              startMinute: 540,
              endMinute: 630,
              color: TaskColor.blue,
            ),
          );
          task = await repo.deferTask(
            taskId: original.id,
            targetPeriodKey: '2026-11-30',
          );
          await repo.createTask(
            const CreateTaskInput(
              title: '并排的短排期',
              granularity: Granularity.day,
              periodKey: '2026-11-30',
              startMinute: 555,
              endMinute: 570,
            ),
          );
        },
      );
      const AppTokens tokens = AppTokens.crispLight;
      Finder keyed(String key) => find.byKey(ValueKey<String>(key));
      Color? background(String key) {
        final Container pane = tester.widget(keyed(key));
        return (pane.decoration! as BoxDecoration).color;
      }

      for (final Size size in const <Size>[Size(900, 620), Size(1440, 900)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(background('day_reference_sidebar'), tokens.bgCanvas);
        expect(background('day_timeline_pane'), tokens.bgSunken);
        expect(find.byType(DeferBadge), findsNWidgets(2));
        expect(
          find.byWidgetPredicate((w) => w is Tooltip && w.message == '顺延 1 次'),
          findsNWidgets(2),
        );
        final Finder badgeText = find.descendant(
          of: find.byType(DeferBadge),
          matching: find.text('1'),
        );
        expect(badgeText, findsNWidgets(2));
        for (final Text number in tester.widgetList<Text>(badgeText)) {
          expect(number.semanticsLabel, '顺延 1 次');
          expect(number.style!.color, tokens.textSecondary);
        }
        final ColoredBox mark = tester.widget(
          keyed('timeline_stripe_${task.id}'),
        );
        expect(mark.color, tokens.taskColor(TaskColor.blue));
        final List<Rect> cards = tester
            .elementList(find.byType(TimelineTaskCard))
            .map((e) => tester.getRect(find.byWidget(e.widget)))
            .toList();
        expect(cards, hasLength(2));
        expect(cards.first.overlaps(cards.last), isFalse);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(keyed('task_edit_${task.id}'));
      await tester.pumpAndSettle();
      expect(keyed('editor_title_input'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect((await env.repo.getById(task.id))!.deferCount, 1);
    },
  );
}
