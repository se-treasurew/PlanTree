import 'dart:ui' show PointerDeviceKind;

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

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

  testWidgets(
    'keeps date navigation positions when the today badge is hidden',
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
      final Finder badge = find.byKey(
        const ValueKey<String>('period_subtitle_badge'),
      );
      expect(tester.widget<Visibility>(badge).visible, isTrue);

      for (final String key in <String>[
        'nav_next_period',
        'nav_prev_period',
        'nav_prev_period',
      ]) {
        await tester.tap(find.byKey(ValueKey<String>(key)));
        await tester.pumpAndSettle();
        for (final String controlKey in controlKeys) {
          expect(
            tester.getRect(find.byKey(ValueKey<String>(controlKey))),
            initialRects[controlKey],
          );
        }
      }
      expect(find.text('2026年11月29日 · 周日'), findsOneWidget);
      expect(tester.widget<Visibility>(badge).visible, isFalse);

      await tester.tap(find.byKey(const ValueKey<String>('nav_today_period')));
      await tester.pumpAndSettle();
      expect(find.text('2026年11月30日 · 周一'), findsOneWidget);
      expect(tester.widget<Visibility>(badge).visible, isTrue);
      for (final String controlKey in controlKeys) {
        expect(
          tester.getRect(find.byKey(ValueKey<String>(controlKey))),
          initialRects[controlKey],
        );
      }
    },
  );

  testWidgets('quick-adds, edits, copies to tomorrow, and navigates via mini calendar', (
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

  testWidgets('creates upper WEEK task, drags DAY task onto it, and safely detaches on parent delete', (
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

  testWidgets('displays 3-day default overdue bar with progressive load-more, catch-up, and defer-today', (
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

  testWidgets('toggles left reference bar and handles Alt+Arrow / Ctrl+T shortcuts', (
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

  testWidgets('independently collapses and expands Week, Month, and Year reference sections', (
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
}
