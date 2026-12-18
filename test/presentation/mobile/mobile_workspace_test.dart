import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/sync_profile.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/sync_engine.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/account_sync_providers.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

void main() {
  const String day = '2026-12-02';

  Future<({LocalTaskRepository tasks, LocalSettingsRepository settings})> pump(
    WidgetTester tester, {
    Future<void> Function(LocalTaskRepository, LocalSettingsRepository)? seed,
    AccountSyncController? accountSync,
    DateTime Function()? clock,
  }) async {
    tester.view.physicalSize = const Size(390, 780);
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
    final LocalPlanningRepository planning = LocalPlanningRepository(
      db,
      clock: clock ?? () => DateTime(2026, 12, 2),
    );
    final LocalSettingsRepository settings = LocalSettingsRepository(db);
    await seed?.call(tasks, settings);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoryProvider.overrideWithValue(planning),
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(settings),
          localClockProvider.overrideWithValue(
            clock ?? () => DateTime(2026, 12, 2),
          ),
          if (accountSync != null)
            accountSyncControllerProvider.overrideWithValue(accountSync),
        ],
        child: MaterialApp(
          theme: AppTheme.crispLight(),
          home: const MobileWorkspace(platformSettings: Text('手机提醒用例')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (tasks: tasks, settings: settings);
  }

  Finder key(String value) => find.byKey(ValueKey<String>(value));

  testWidgets(
    'mobile settings keep switches inline and backup actions touchable',
    (tester) async {
      final data = await pump(tester);
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_nav_settings'));
      await tester.pumpAndSettle();
      final week = key('setting_toggle_week');
      final toggle = find.descendant(
        of: week,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is AnimatedContainer && widget.constraints?.maxWidth == 40,
        ),
      );
      expect(tester.getSize(toggle), const Size(40, 22));
      expect(
        tester.getCenter(toggle).dy,
        closeTo(tester.getCenter(week).dy, 1),
      );
      expect(tester.getSize(week).height, greaterThanOrEqualTo(48));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect((await data.settings.getSettings()).weekViewEnabled, isFalse);
      await data.settings.setViewEnabled(Granularity.month, false);
      await data.settings.setViewEnabled(Granularity.year, false);
      await tester.pumpAndSettle();
      await tester.tap(key('setting_toggle_day'));
      await tester.pumpAndSettle();
      expect((await data.settings.getSettings()).dayViewEnabled, isTrue);
      expect(find.text('至少保留一个时间尺度视图开启'), findsOneWidget);
      for (final id in [
        'settings_export_json_button',
        'settings_restore_json_button',
        'settings_check_update_button',
      ]) {
        await tester.ensureVisible(key(id));
        await tester.pumpAndSettle();
        expect(key(id).hitTestable(), findsOneWidget);
        expect(tester.getSize(key(id)).height, greaterThanOrEqualTo(48));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('midnight and resume refresh overdue without navigating', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 2, 23, 59, 55);
    await pump(
      tester,
      clock: () => now,
      seed: (tasks, settings) async {
        for (final date in [day, '2026-12-03']) {
          await tasks.createTask(
            CreateTaskInput(
              title: '跨日 $date',
              granularity: Granularity.day,
              periodKey: date,
            ),
          );
        }
      },
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(MobileWorkspace)),
    );
    expect(key('overdue_bar_toggle'), findsNothing);
    now = DateTime(2026, 12, 3);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(key('overdue_bar_toggle'), findsOneWidget);
    expect(container.read(overdueDayPageProvider).recentThreeDayCount, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = DateTime(2026, 12, 4, 8);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(container.read(overdueDayPageProvider).recentThreeDayCount, 2);
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));
    expect(find.text('跨日 $day'), findsOneWidget);
  });

  testWidgets(
    'short landscape shares scrolling between overdue actions and current tasks',
    (tester) async {
      final data = await pump(
        tester,
        seed: (tasks, settings) async {
          for (final date in [day, '2026-12-01', '2026-11-30']) {
            await tasks.createTask(
              CreateTaskInput(
                title: '横屏 $date',
                granularity: Granularity.day,
                periodKey: date,
              ),
            );
          }
        },
      );
      tester.view.physicalSize = const Size(640, 320);
      await tester.pumpAndSettle();
      final toggle = key('overdue_bar_toggle');
      expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect((await data.settings.getSettings()).mobileOverdueExpanded, isTrue);
      for (final item in [find.text('横屏 2026-11-30'), find.text('横屏 $day')]) {
        final scrollable = find
            .descendant(
              of: find.byKey(const PageStorageKey('mobile_day_2026-12-02')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(item, 64, scrollable: scrollable);
        await tester.pumpAndSettle();
        expect(item.hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'overdue stays above quick entry on long days and restores expansion',
    (tester) async {
      final data = await pump(
        tester,
        seed: (tasks, settings) async {
          for (int i = 0; i < 20; i++) {
            await tasks.createTask(
              CreateTaskInput(
                title: '当天第$i 项',
                granularity: Granularity.day,
                periodKey: day,
              ),
            );
          }
          for (final date in ['2026-12-01', '2026-10-07']) {
            await tasks.createTask(
              CreateTaskInput(
                title: '逾期 $date',
                granularity: Granularity.day,
                periodKey: date,
              ),
            );
          }
        },
      );
      final bar = key('overdue_bar_toggle');
      final list = find.byKey(
        const PageStorageKey<String>('mobile_day_2026-12-02'),
      );
      expect(find.text('1+'), findsOneWidget);
      final origin = tester.getRect(bar);
      await tester.drag(list, const Offset(0, -420));
      await tester.pumpAndSettle();
      expect(tester.getRect(bar), origin);
      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect((await data.settings.getSettings()).mobileOverdueExpanded, isTrue);
      expect(find.text('逾期 2026-12-01'), findsOneWidget);
      await tester.ensureVisible(key('overdue_load_more_button'));
      await tester.tap(key('overdue_load_more_button'));
      await tester.pumpAndSettle();
      expect(find.text('逾期 2026-10-07'), findsOneWidget);
      await tester.tap(key('mobile_day_timeline'));
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_day_list'));
      await tester.pumpAndSettle();
      expect(find.text('收起'), findsOneWidget);
      await tester.tap(bar);
      await tester.pumpAndSettle();
      expect(
        (await data.settings.getSettings()).mobileOverdueExpanded,
        isFalse,
      );
      expect(
        tester.getBottomLeft(bar).dy,
        lessThanOrEqualTo(tester.getTopLeft(key('mobile_day_quick_title')).dy),
      );
    },
  );

  testWidgets(
    'upper goals show only enabled periods and remember collapsed groups',
    (tester) async {
      await pump(
        tester,
        seed: (tasks, settings) async {
          await settings.setViewEnabled(Granularity.month, false);
          await tasks.createTask(
            const CreateTaskInput(
              title: '年度计划',
              granularity: Granularity.year,
              periodKey: '2026',
            ),
          );
        },
      );
      await tester.tap(key('mobile_day_upper_goals'));
      await tester.pumpAndSettle();
      expect(key('mobile_upper_toggle_month'), findsNothing);
      expect(find.text('年任务 · 2026'), findsOneWidget);
      await tester.tap(key('mobile_upper_toggle_year'));
      await tester.pumpAndSettle();
      expect(find.text('年度计划'), findsNothing);
      await tester.tap(find.byTooltip('关闭上层目标'));
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_day_upper_goals'));
      await tester.pumpAndSettle();
      expect(find.text('年度计划'), findsNothing);
      await tester.tap(key('mobile_upper_add_year'));
      await tester.pumpAndSettle();
      await tester.enterText(key('editor_title_input'), '新年度目标');
      await tester.tap(key('editor_save_button'));
      await tester.pumpAndSettle();
      expect(find.text('新年度目标'), findsOneWidget);
      expect(find.text('年度计划'), findsOneWidget);
    },
  );

  testWidgets(
    'creates, links, completes, edits and deletes a scheduled day task',
    (WidgetTester tester) async {
      late TaskItem parent;
      final data = await pump(
        tester,
        seed: (LocalTaskRepository tasks, _) async {
          parent = await tasks.createTask(
            const CreateTaskInput(
              title: '上级目标',
              granularity: Granularity.week,
              periodKey: '2026-W49',
            ),
          );
        },
      );
      await tester.tap(key('mobile_add_task'));
      await tester.pumpAndSettle();
      await tester.enterText(key('editor_title_input'), '手机新建任务');
      await tester.ensureVisible(key('editor_parent_dropdown'));
      await tester.tap(key('editor_parent_dropdown'));
      await tester.pumpAndSettle();
      await tester.tap(key('reparent_option_${parent.id}'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('editor_enable_schedule'));
      await tester.tap(key('editor_enable_schedule'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('editor_save_button'));
      await tester.tap(key('editor_save_button'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('已排期'), findsOneWidget);
      expect(find.text('09:00–09:30'), findsOneWidget);
      final TaskItem task = (await data.tasks.getByPeriod(
        Granularity.day,
        day,
      )).single;
      expect(task.parentId, parent.id);

      await tester.tap(key('mobile_task_status_${task.id}'));
      await tester.pumpAndSettle();
      expect((await data.tasks.getById(task.id))?.isDone, isTrue);
      await tester.tap(key('mobile_task_edit_${task.id}'));
      await tester.pumpAndSettle();
      await tester.enterText(key('editor_title_input'), '手机已编辑');
      await tester.ensureVisible(key('editor_save_button'));
      await tester.tap(key('editor_save_button'));
      await tester.pumpAndSettle();
      expect(find.text('手机已编辑'), findsOneWidget);
      await tester.tap(key('mobile_task_menu_${task.id}'));
      await tester.pumpAndSettle();
      final Finder sheet = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('删除任务'),
        160,
        scrollable: sheet,
      );
      await tester.tap(find.text('删除任务'));
      await tester.pumpAndSettle();
      await tester.tap(key('confirm_delete_button'));
      await tester.pumpAndSettle();
      expect(await data.tasks.getById(task.id), isNull);
      expect(await data.tasks.getById(parent.id), isNotNull);
    },
  );

  testWidgets(
    'navigates the four scales, tree, and mobile settings at phone width',
    (WidgetTester tester) async {
      await pump(
        tester,
        seed: (LocalTaskRepository tasks, _) async {
          final TaskItem parent = await tasks.createTask(
            const CreateTaskInput(
              title: '年度目标',
              granularity: Granularity.year,
              periodKey: '2026',
            ),
          );
          await tasks.createTask(
            CreateTaskInput(
              title: '当天计划',
              granularity: Granularity.day,
              periodKey: day,
              parentId: parent.id,
            ),
          );
        },
      );
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(MobileWorkspace)),
        listen: false,
      );
      for (final AppSection section in <AppSection>[
        AppSection.week,
        AppSection.month,
        AppSection.year,
        AppSection.day,
      ]) {
        await tester.tap(key('mobile_scale_${section.name}'));
        await tester.pumpAndSettle();
        expect(container.read(shellNavigationProvider), section);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(key('mobile_next_period'));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));
      await tester.tap(key('mobile_current_period'));
      await tester.pumpAndSettle();
      expect(find.text('当天计划'), findsOneWidget);
      await tester.tap(key('mobile_nav_tree'));
      await tester.pumpAndSettle();
      expect(find.text('年度目标'), findsOneWidget);
      expect(find.text('当天计划'), findsOneWidget);
      await tester.tap(key('mobile_nav_settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('手机提醒用例'), 160);
      expect(find.text('手机提醒用例'), findsOneWidget);
      expect(find.text('桌面与后台'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('opens touch relation actions and retains hidden-view detail', (
    WidgetTester tester,
  ) async {
    late String taskId;
    await pump(
      tester,
      seed:
          (LocalTaskRepository tasks, LocalSettingsRepository settings) async {
            final TaskItem goal = await tasks.createTask(
              const CreateTaskInput(
                title: '周目标',
                granularity: Granularity.week,
                periodKey: '2026-W49',
              ),
            );
            final TaskItem task = await tasks.createTask(
              CreateTaskInput(
                title: '隐藏日任务',
                granularity: Granularity.day,
                periodKey: day,
                parentId: goal.id,
              ),
            );
            taskId = task.id;
            await settings.setViewEnabled(Granularity.day, false);
          },
    );
    expect(key('mobile_scale_day'), findsNothing);
    await tester.ensureVisible(key('mobile_period_$day'));
    await tester.tap(key('mobile_period_$day'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_task_menu_$taskId'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看关联复盘树'));
    await tester.pumpAndSettle();
    expect(find.text('关联复盘树'), findsOneWidget);
    expect(find.textContaining('视图已隐藏'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick adds on the selected day and opens upper goals', (
    WidgetTester tester,
  ) async {
    final data = await pump(
      tester,
      seed: (LocalTaskRepository tasks, _) async {
        await tasks.createTask(
          const CreateTaskInput(
            title: '当周上层任务',
            granularity: Granularity.week,
            periodKey: '2026-W49',
          ),
        );
      },
    );
    await tester.tap(key('mobile_next_period'));
    await tester.pumpAndSettle();
    await tester.enterText(key('mobile_day_quick_title'), '  快速录入  ');
    await tester.pump();
    await tester.tap(key('mobile_day_quick_submit'));
    await tester.pumpAndSettle();
    expect(find.text('快速录入'), findsOneWidget);
    expect(await data.tasks.getByPeriod(Granularity.day, day), isEmpty);
    expect(
      (await data.tasks.getByPeriod(
        Granularity.day,
        '2026-12-03',
      )).single.title,
      '快速录入',
    );

    final TextField entry = tester.widget<TextField>(
      key('mobile_day_quick_title'),
    );
    expect(entry.controller!.text, isEmpty);
    expect(entry.focusNode!.hasFocus, isTrue);
    await tester.enterText(key('mobile_day_quick_title'), '连续录入');
    await tester.pump();
    await tester.tap(key('mobile_day_quick_submit'));
    await tester.pumpAndSettle();
    expect(find.text('连续录入'), findsOneWidget);
    expect(
      await data.tasks.getByPeriod(Granularity.day, '2026-12-03'),
      hasLength(2),
    );

    await tester.tap(key('mobile_day_upper_goals'));
    await tester.pumpAndSettle();
    expect(find.text('当周上层任务'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'arranges an unscheduled task with confirmation and guards stale undo',
    (WidgetTester tester) async {
      late TaskItem task;
      final data = await pump(
        tester,
        seed: (LocalTaskRepository tasks, _) async {
          task = await tasks.createTask(
            const CreateTaskInput(
              title: '可排期任务',
              granularity: Granularity.day,
              periodKey: day,
            ),
          );
          await tasks.createTask(
            const CreateTaskInput(
              title: '已有排期',
              granularity: Granularity.day,
              periodKey: day,
              startMinute: 550,
              endMinute: 560,
            ),
          );
        },
      );
      await tester.longPress(key('mobile_task_edit_${task.id}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('安排时间'));
      await tester.pumpAndSettle();
      await tester.enterText(key('editor_开始_input'), '905');
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_schedule_save'));
      await tester.pumpAndSettle();
      expect(find.text('日程重叠'), findsOneWidget);
      await tester.tap(key('schedule_overlap_cancel'));
      await tester.pumpAndSettle();
      expect(find.text('905'), findsOneWidget);
      expect((await data.tasks.getById(task.id))?.startMinute, isNull);
      await tester.tap(key('mobile_schedule_save'));
      await tester.pumpAndSettle();
      await tester.tap(key('schedule_overlap_save'));
      await tester.pumpAndSettle();
      expect((await data.tasks.getById(task.id))?.startMinute, 545);
      expect(find.text('09:05–09:30'), findsOneWidget);

      await data.tasks.updateTask(
        UpdateTaskInput(taskId: task.id, startMinute: 600, endMinute: 630),
      );
      await tester.pump();
      await tester.tap(key('snackbar_action_button'));
      await tester.pumpAndSettle();
      expect((await data.tasks.getById(task.id))?.startMinute, 600);
      expect(find.textContaining('排期或状态已变化'), findsOneWidget);

      await data.settings.setDayTimelineEnabled(false);
      await tester.pumpAndSettle();
      expect(key('mobile_day_timeline'), findsNothing);
      expect(find.text('10:00–10:30'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'short landscape rail leaves tasks reachable and preserves draft on rotation',
    (tester) async {
      await pump(
        tester,
        seed: (tasks, settings) async {
          await tasks.createTask(
            const CreateTaskInput(
              title: '横屏当天事项',
              periodKey: day,
              granularity: Granularity.day,
            ),
          );
        },
      );
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetViewInsets);
      final quick = key('mobile_day_quick_title');
      await tester.enterText(quick, '转屏草稿');
      tester.view.physicalSize = const Size(640, 320);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(key('mobile_nav_calendar')).right,
        lessThanOrEqualTo(64),
      );
      await tester.ensureVisible(find.text('横屏当天事项'));
      await tester.pumpAndSettle();
      expect(find.text('横屏当天事项').hitTestable(), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 190);
      await tester.pumpAndSettle();
      expect(key('mobile_nav_calendar'), findsNothing);
      expect(find.text('转屏草稿'), findsOneWidget);
      expect(tester.widget<TextField>(quick).focusNode!.hasFocus, isTrue);
      tester.view.resetViewInsets();
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      expect(find.text('转屏草稿'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'double-size text keeps the landscape calendar header above the IME draft',
    (tester) async {
      await pump(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetViewInsets);
      final entry = key('mobile_day_quick_title');
      await tester.enterText(entry, '横屏草稿');
      tester.view.viewInsets = const FakeViewPadding(bottom: 196);
      for (final width in [568.0, 640.0, 912.0]) {
        tester.view.physicalSize = Size(width, 320);
        await tester.pumpAndSettle();
        expect(find.text('横屏草稿'), findsOneWidget);
        expect(tester.getRect(entry).bottom, lessThanOrEqualTo(124));
        expect(tester.getRect(entry).height, greaterThanOrEqualTo(48));
        for (final id in [
          'mobile_period_picker',
          'mobile_current_period',
          'mobile_add_task',
          'mobile_scale_day',
          'mobile_scale_year',
        ]) {
          final button = key(id);
          expect(button.hitTestable(), findsOneWidget, reason: '$width $id');
          expect(tester.getRect(button).height, greaterThanOrEqualTo(48));
          expect(
            tester.getRect(button).bottom,
            lessThanOrEqualTo(tester.getRect(entry).top),
            reason: '$width $id',
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'keeps quick entry visible while typing over a landscape timeline',
    (WidgetTester tester) async {
      final data = await pump(tester);
      addTearDown(tester.view.resetViewInsets);
      tester.view.physicalSize = const Size(640, 360);
      await tester.pumpAndSettle();
      final Finder list = find.byKey(
        const PageStorageKey<String>('mobile_day_2026-12-02'),
      );
      expect(
        tester.getBottomLeft(list).dy,
        lessThanOrEqualTo(tester.getTopLeft(key('mobile_day_quick_title')).dy),
      );
      await tester.tap(key('mobile_day_timeline'));
      await tester.pumpAndSettle();
      await tester.showKeyboard(key('mobile_day_quick_title'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 265);
      await tester.pumpAndSettle();
      await tester.enterText(key('mobile_day_quick_title'), '横屏快录');
      expect(
        tester.getBottomRight(key('mobile_day_quick_submit')).dy,
        lessThanOrEqualTo(95),
      );
      expect(key('mobile_nav_calendar'), findsNothing);
      expect(key('mobile_period_picker'), findsOneWidget);
      expect(key('mobile_timeline_scroll'), findsOneWidget);
      expect(key('mobile_day_list'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        (await data.tasks.getByPeriod(Granularity.day, day)).single.title,
        '横屏快录',
      );
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(key('mobile_timeline_scroll'), findsOneWidget);
    },
  );

  testWidgets(
    'tap on the timeline dismisses quick input without creating a task',
    (WidgetTester tester) async {
      await pump(tester);
      await tester.tap(key('mobile_day_timeline'));
      await tester.pumpAndSettle();
      final Finder quick = key('mobile_day_quick_title');
      await tester.enterText(quick, '保留草稿');
      await tester.pumpAndSettle();
      final FocusNode focus = tester.widget<TextField>(quick).focusNode!;
      expect(focus.hasFocus, isTrue);
      final Offset point = tester.getCenter(key('mobile_timeline_scroll'));
      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isFalse);
      expect(tester.widget<TextField>(quick).controller!.text, '保留草稿');
      expect(key('mobile_task_editor'), findsNothing);

      await tester.tapAt(point);
      await tester.pumpAndSettle();
      expect(key('mobile_task_editor'), findsOneWidget);
    },
  );

  testWidgets(
    'back closes text input and editor before prompting for app exit',
    (WidgetTester tester) async {
      int exits = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'SystemNavigator.pop') exits++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      addTearDown(tester.view.resetViewInsets);
      await pump(tester);
      final Finder quick = key('mobile_day_quick_title');
      await tester.enterText(quick, '草稿');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(quick).focusNode?.hasFocus, isFalse);
      expect(find.text('退出 PlanTree？'), findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();

      await tester.tap(key('mobile_add_task'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(key('mobile_task_editor'), findsNothing);
      expect(find.text('退出 PlanTree？'), findsNothing);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('退出 PlanTree？'), findsOneWidget);
      await tester.tap(key('mobile_exit_cancel'));
      await tester.pumpAndSettle();
      expect(exits, 0);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_exit_confirm'));
      await tester.pumpAndSettle();
      expect(exits, 1);
    },
  );

  testWidgets('default offline mode does not show a sync warning', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(key('mobile_nav_sync_attention'), findsNothing);
  });

  testWidgets('account authentication errors surface through settings', (
    WidgetTester tester,
  ) async {
    final _WorkspaceSyncController controller = _WorkspaceSyncController(
      AccountSyncState(
        account: _syncAccount(),
        sync: const SyncStatus(phase: SyncPhase.needsAttention, error: '登录已失效'),
      ),
    );
    await pump(tester, accountSync: controller);

    expect(key('mobile_nav_sync_attention'), findsOneWidget);
    await tester.tap(key('mobile_nav_settings'));
    await tester.pumpAndSettle();
    expect(find.text('同步需要处理'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('configured accounts only warn for actual conflicts', (
    WidgetTester tester,
  ) async {
    final _WorkspaceSyncController controller = _WorkspaceSyncController(
      AccountSyncState(
        account: _syncAccount(),
        sync: const SyncStatus(phase: SyncPhase.synced),
      ),
    );
    await pump(tester, accountSync: controller);
    expect(key('mobile_nav_sync_attention'), findsNothing);

    controller.items = const <SyncConflictItem>[
      SyncConflictItem(
        id: 'conflict',
        taskId: 'task',
        field: 'title',
        localValue: '本地标题',
        remoteValue: '云端标题',
        createdAt: 1000,
      ),
    ];
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(MobileWorkspace)),
      listen: false,
    );
    container.invalidate(accountSyncConflictsProvider);
    await tester.pumpAndSettle();
    expect(key('mobile_nav_sync_attention'), findsOneWidget);

    await tester.tap(key('mobile_nav_settings'));
    await tester.pumpAndSettle();
    expect(find.text('1 处同步冲突待处理'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

SyncAccount _syncAccount() => SyncAccount(
  server: Uri.parse('https://sync.example.invalid'),
  userId: 'user',
  username: 'planner',
);

class _WorkspaceSyncController implements AccountSyncController {
  _WorkspaceSyncController(this.state);

  @override
  AccountSyncState state;

  List<SyncConflictItem> items = <SyncConflictItem>[];

  @override
  Stream<AccountSyncState> get changes =>
      const Stream<AccountSyncState>.empty();

  @override
  Future<List<SyncConflictItem>> conflicts() async =>
      List<SyncConflictItem>.of(items);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}
