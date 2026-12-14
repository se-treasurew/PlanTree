import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree.dart';
import 'package:plantree/presentation/mobile/mobile_period_view.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/workspace_providers.dart';
import 'package:plantree/presentation/views/month/month_view.dart';
import 'package:plantree/presentation/views/tree_review/tree_review_view.dart';
import 'package:plantree/presentation/views/week/week_view.dart';
import 'package:plantree/presentation/views/year/year_view.dart';
import 'package:plantree/presentation/widgets/period_formatters.dart';

final _now = DateTime(2027, 1, 4, 10);
Finder _key(String value) => find.byKey(ValueKey(value));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<({LocalTaskRepository repo, ProviderContainer scope})> _pump(
  WidgetTester tester,
  Widget view, {
  bool mobile = false,
  double scale = 1,
  DateTime Function()? clock,
  required Future<void> Function(LocalTaskRepository) seed,
}) async {
  tester.view.physicalSize = mobile
      ? const Size(320, 740)
      : const Size(1280, 810);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  final repo = LocalTaskRepository(db);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await db.close();
  });
  await seed(repo);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        taskRepositoryProvider.overrideWithValue(repo),
        settingsRepositoryProvider.overrideWithValue(
          LocalSettingsRepository(db),
        ),
        localClockProvider.overrideWithValue(clock ?? () => _now),
      ],
      child: MaterialApp(
        theme: AppTheme.crispLight().copyWith(
          platform: mobile ? TargetPlatform.android : TargetPlatform.windows,
        ),
        home: Scaffold(body: view),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (
    repo: repo,
    scope: ProviderScope.containerOf(
      tester.element(find.byWidget(view)),
      listen: false,
    ),
  );
}

Future<TaskItem> _create(
  LocalTaskRepository repo,
  String title,
  Granularity scale,
  String period, {
  String? parentId,
}) => repo.createTask(
  CreateTaskInput(
    title: title,
    granularity: scale,
    periodKey: period,
    parentId: parentId,
  ),
);

void main() {
  test('compact tree ranges retain both years across a boundary', () {
    for (final (scale, origin, current, label) in [
      (Granularity.day, '2026-12-07', '2026-12-14', '12/07→12/14'),
      (Granularity.week, '2026-W49', '2026-W51', 'W49→W51'),
      (Granularity.week, '2026-W53', '2027-W01', '2026-W53→2027-W01'),
      (Granularity.month, '2026-11', '2026-12', '11月→12月'),
      (Granularity.year, '2025', '2026', '2025→2026'),
    ]) {
      final task = TaskItem(
        id: 'sample',
        title: '任务',
        granularity: scale,
        periodKey: current,
        originalPeriodKey: origin,
        deferCount: 2,
        createdAtUtcMs: 1,
        updatedAtUtcMs: 2,
      );
      expect(PeriodFormatters.compactDeferRange(task), label);
    }
  });

  testWidgets(
    'resuming after a month boundary rechecks a deferred task without moving it',
    (tester) async {
      var clock = DateTime(2027, 1, 31, 22);
      late TaskItem goal;
      final data = await _pump(
        tester,
        const MonthView(),
        clock: () => clock,
        seed: (repo) async {
          goal = await _create(repo, '月末盘点', Granularity.month, '2026-12');
          await repo.deferTask(taskId: goal.id, targetPeriodKey: '2027-01');
        },
      );
      expect(_key('task_deferred_${goal.id}'), findsOneWidget);
      expect(_key('task_overdue_${goal.id}'), findsNothing);
      clock = DateTime(2027, 2, 1, 9);
      data.scope.invalidate(localCalendarDayProvider);
      await tester.pumpAndSettle();
      expect(_key('task_deferred_${goal.id}'), findsOneWidget);
      expect(_key('task_overdue_${goal.id}'), findsOneWidget);
      expect(_key('overdue_goals_month'), findsOneWidget);
      final current = (await data.repo.getById(goal.id))!;
      expect(current.originalPeriodKey, '2026-12');
      expect(current.periodKey, '2027-01');
      expect(current.deferCount, 1);
    },
  );

  for (final view in [const WeekView(), const MonthView()]) {
    testWidgets('${view.runtimeType} shows the history of deferred day tasks', (
      tester,
    ) async {
      late TaskItem task;
      await _pump(
        tester,
        view,
        seed: (repo) async {
          task = await _create(repo, '整理材料', Granularity.day, '2026-12-21');
          await repo.deferTask(taskId: task.id, targetPeriodKey: '2027-01-04');
        },
      );
      expect(_key('task_deferred_${task.id}'), findsOneWidget);
      expect(
        find.byTooltip('顺延 1 次 · 2026-12-21 → 2027-01-04'),
        findsOneWidget,
      );
      expect(_key('task_overdue_${task.id}'), findsNothing);
    });
  }

  testWidgets(
    'monthly backlog supports an explicit future target and cancellation',
    (tester) async {
      late TaskItem goal, cancelled, child;
      final data = await _pump(
        tester,
        const MonthView(),
        seed: (repo) async {
          goal = await _create(repo, '季度预算', Granularity.month, '2026-11');
          cancelled = await _create(repo, '不再跟进', Granularity.month, '2026-12');
          child = await _create(
            repo,
            '预算初稿',
            Granularity.week,
            '2026-W47',
            parentId: goal.id,
          );
        },
      );
      await _tap(tester, _key('overdue_goals_month'));
      expect(find.text('逾期月任务 (2)'), findsOneWidget);
      await _tap(tester, _key('overdue_cancel_${cancelled.id}'));
      expect(
        (await data.repo.getById(cancelled.id))!.status,
        TaskStatus.cancelled,
      );
      await _tap(tester, _key('overdue_goals_month'));
      expect(find.text('逾期月任务 (1)'), findsOneWidget);
      await _tap(tester, _key('overdue_defer_pick_${goal.id}'));
      expect(find.text('月 · 2027-01'), findsOneWidget);
      await _tap(tester, _key('period_picker_next'));
      await _tap(tester, _key('period_picker_next'));
      await _tap(tester, _key('period_picker_confirm'));
      final moved = (await data.repo.getById(goal.id))!;
      expect(moved.periodKey, '2027-03');
      expect(moved.originalPeriodKey, '2026-11');
      expect(moved.deferCount, 1);
      final unchanged = (await data.repo.getById(child.id))!;
      expect(unchanged.periodKey, '2026-W47');
      expect(unchanged.parentId, goal.id);
      expect(_key('overdue_goals_month'), findsNothing);
    },
  );

  testWidgets('a concurrent parent change wins over a stale deferral prompt', (
    tester,
  ) async {
    late TaskItem task, target, synced;
    final data = await _pump(
      tester,
      const WeekView(),
      seed: (repo) async {
        final parent = await _create(repo, '原计划', Granularity.year, '2026');
        target = await _create(repo, '本年计划', Granularity.year, '2027');
        synced = await _create(repo, '另一端选择的目标', Granularity.month, '2027-01');
        task = await _create(
          repo,
          '讨论绩效',
          Granularity.week,
          '2026-W53',
          parentId: parent.id,
        );
      },
    );
    await _tap(tester, _key('overdue_goals_week'));
    await _tap(tester, _key('overdue_defer_today_${task.id}'));
    await _tap(tester, find.text('改挂'));
    await data.repo.reparentTask(taskId: task.id, newParentId: synced.id);
    await tester.pumpAndSettle();
    await _tap(tester, _key('reparent_option_${target.id}'));
    expect((await data.repo.getById(task.id))!.parentId, synced.id);
    expect(find.textContaining('上级目标已变化'), findsOneWidget);
  });

  testWidgets(
    'mobile changed period still offers a parent change after the row disappears',
    (tester) async {
      late TaskItem parent, task;
      final data = await _pump(
        tester,
        const MobilePeriodView(granularity: Granularity.week),
        mobile: true,
        scale: 1.5,
        seed: (repo) async {
          parent = await _create(repo, '年初计划', Granularity.month, '2027-01');
          task = await _create(
            repo,
            '跟进采购合同',
            Granularity.week,
            '2027-W01',
            parentId: parent.id,
          );
        },
      );
      await _tap(tester, _key('mobile_calendar_goals'));
      await _tap(tester, _key('goal_defer_${task.id}'));
      await _tap(tester, _key('period_picker_confirm'));
      expect((await data.repo.getById(task.id))!.parentId, parent.id);
      expect(_key('goal_defer_${task.id}'), findsNothing);
      await _tap(tester, find.text('改挂'));
      final search = _key('parent_picker_search');
      await _tap(tester, search);
      tester.view.viewInsets = const FakeViewPadding(bottom: 385);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.enterText(search, '年初');
      await tester.pumpAndSettle();
      expect(find.text('年初计划'), findsOneWidget);
      await tester.enterText(search, '');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _tap(tester, _key('reparent_option_root'));
      final moved = (await data.repo.getById(task.id))!;
      expect(moved.parentId, isNull);
      expect(moved.originalPeriodKey, '2027-W01');
      expect(moved.periodKey, '2027-W02');
      expect(moved.deferCount, 1);
    },
  );

  testWidgets(
    'mobile deferred date can be picked in landscape with large text',
    (tester) async {
      final data = await _pump(
        tester,
        const MobileGoalTree(),
        mobile: true,
        scale: 1.5,
        seed: (repo) async {
          final task = await _create(
            repo,
            '下周跟进',
            Granularity.week,
            '2027-W01',
          );
          await repo.deferTask(taskId: task.id, targetPeriodKey: '2027-W02');
        },
      );
      tester.view.physicalSize = const Size(740, 320);
      data.scope
          .read(treeOverviewFilterProvider.notifier)
          .select(TreeOverviewFilter.deferred);
      await tester.pumpAndSettle();
      await _tap(tester, _key('tree_deferred_date'));
      await _tap(tester, _key('mini_cal_day_2027-01-12'));
      expect(data.scope.read(selectedDateProvider), DateTime(2027, 1, 12));
      expect(tester.widget<Text>(_key('tree_match_count')).data, '1');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'narrow desktop keeps both timing filters reachable with enlarged text',
    (tester) async {
      await _pump(
        tester,
        const TreeReviewView(),
        scale: 1.5,
        seed: (repo) async {
          await _create(repo, '已结束的月任务', Granularity.month, '2026-12');
        },
      );
      tester.view.physicalSize = const Size(830, 620);
      await tester.pumpAndSettle();
      expect(_key('tree_filter_deferred').hitTestable(), findsOneWidget);
      expect(_key('tree_filter_overdue').hitTestable(), findsOneWidget);
      await _tap(tester, _key('tree_filter_overdue'));
      expect(find.text('已结束的月任务'), findsOneWidget);
      expect(find.text('逾期'), findsOneWidget);
    },
  );

  for (final (g, desktop, catchUp, next) in [
    (Granularity.week, const WeekView(), '本周', '下周'),
    (Granularity.month, const MonthView(), '本月', '下月'),
    (Granularity.year, const YearView(), '今年', '明年'),
  ]) {
    final current = g.periodKeyForDate(_now);
    final origin = g.shiftPeriodKey(current, -2);
    final destination = g.shiftPeriodKey(current, 1);
    for (final mobile in [false, true]) {
      testWidgets(
        '${mobile ? 'mobile' : 'desktop'} ${g.name} catches up and defers again',
        (tester) async {
          late TaskItem task;
          final data = await _pump(
            tester,
            mobile ? MobilePeriodView(granularity: g) : desktop,
            mobile: mobile,
            scale: mobile ? 1.5 : 1,
            seed: (repo) async {
              task = await _create(repo, '较早的${g.label}任务', g, origin);
              final done = await _create(repo, '已完成', g, origin);
              await repo.setTaskStatus(
                taskId: done.id,
                status: TaskStatus.done,
              );
              await _create(repo, '其他粒度', Granularity.day, '2027-01-01');
            },
          );
          expect(find.text('逾期 1'), findsOneWidget);
          await _tap(tester, _key('overdue_goals_${g.name}'));
          expect(find.text(task.title), findsOneWidget);
          expect(find.text('顺延至$catchUp'), findsOneWidget);
          expect(find.text('已完成'), findsNothing);
          await _tap(tester, _key('overdue_defer_today_${task.id}'));
          final moved = (await data.repo.getById(task.id))!;
          expect(moved.periodKey, current);
          expect(moved.originalPeriodKey, origin);
          expect(moved.deferCount, 1);
          expect(_key('overdue_goals_${g.name}'), findsNothing);
          if (mobile) {
            await _tap(tester, _key('mobile_calendar_goals'));
            expect(find.text('来自 $origin'), findsOneWidget);
          } else {
            expect(_key('task_deferred_${task.id}'), findsOneWidget);
          }
          await _tap(tester, _key('goal_defer_${task.id}'));
          expect(find.text('${g.label} · $destination'), findsOneWidget);
          await _tap(tester, _key('period_picker_cancel'));
          expect((await data.repo.getById(task.id))!.deferCount, 1);
          if (mobile) {
            await _tap(tester, _key('mobile_task_menu_${task.id}'));
            expect(find.textContaining('$origin → $current'), findsOneWidget);
            await tester.scrollUntilVisible(
              find.text('顺延至$next'),
              100,
              scrollable: find
                  .descendant(
                    of: find.byType(BottomSheet),
                    matching: find.byType(Scrollable),
                  )
                  .last,
            );
          } else {
            await tester.tap(
              find.text(task.title),
              kind: PointerDeviceKind.mouse,
              buttons: kSecondaryMouseButton,
            );
            await tester.pumpAndSettle();
          }
          await _tap(tester, find.text('顺延至$next'));
          final twice = (await data.repo.getById(task.id))!;
          expect(twice.periodKey, destination);
          expect(twice.originalPeriodKey, origin);
          expect(twice.deferCount, 2);
          expect(_key('goal_defer_${task.id}'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'weekly catch-up keeps the original parent until an explicit change',
    (tester) async {
      late TaskItem source, goal, target;
      final data = await _pump(
        tester,
        const WeekView(),
        seed: (repo) async {
          source = await _create(repo, '上月目标', Granularity.month, '2026-12');
          target = await _create(repo, '本月目标', Granularity.month, '2027-01');
          goal = await _create(
            repo,
            '跨年周任务',
            Granularity.week,
            '2026-W53',
            parentId: source.id,
          );
        },
      );
      await _tap(tester, _key('overdue_goals_week'));
      await _tap(tester, _key('overdue_defer_today_${goal.id}'));
      expect((await data.repo.getById(goal.id))!.parentId, source.id);
      expect(find.textContaining('保留原父任务'), findsOneWidget);
      await _tap(tester, find.text('改挂'));
      await _tap(tester, _key('reparent_option_${target.id}'));
      final moved = (await data.repo.getById(goal.id))!;
      expect(moved.parentId, target.id);
      expect(moved.periodKey, '2027-W01');
      expect(moved.originalPeriodKey, '2026-W53');
      expect(moved.deferCount, 1);
      expect((await data.repo.getById(source.id))!.status, TaskStatus.todo);
    },
  );

  testWidgets(
    'weekly goals become overdue at local midnight while browsing the previous week',
    (tester) async {
      var clock = DateTime(2027, 1, 3, 23, 59, 58);
      late TaskItem goal;
      final data = await _pump(
        tester,
        const WeekView(),
        clock: () => clock,
        seed: (repo) async {
          goal = await _create(repo, '跨年周', Granularity.week, '2026-W53');
        },
      );
      expect(_key('overdue_goals_week'), findsNothing);
      clock = DateTime(2027, 1, 4);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(_key('overdue_goals_week'), findsOneWidget);
      expect(_key('task_overdue_${goal.id}'), findsOneWidget);
      expect((await data.repo.getById(goal.id))!.periodKey, '2026-W53');
      await _tap(tester, _key('overdue_goals_week'));
      await _tap(tester, _key('overdue_done_${goal.id}'));
      expect(_key('overdue_goals_week'), findsNothing);
      expect(_key('task_overdue_${goal.id}'), findsNothing);
    },
  );

  for (final mobile in [false, true]) {
    testWidgets(
      '${mobile ? 'mobile' : 'desktop'} tree filters by destination, keeps only ancestors, and restores folds',
      (tester) async {
        late TaskItem source, goal, future;
        final data = await _pump(
          tester,
          mobile ? const MobileGoalTree() : const TreeReviewView(),
          mobile: mobile,
          seed: (repo) async {
            source = await _create(repo, '原父任务', Granularity.week, '2026-W53');
            goal = await _create(
              repo,
              '本日顺延',
              Granularity.day,
              '2027-01-02',
              parentId: source.id,
            );
            await repo.deferTask(
              taskId: goal.id,
              targetPeriodKey: '2027-01-04',
            );
            future = await _create(
              repo,
              '次日顺延',
              Granularity.day,
              '2027-01-02',
              parentId: source.id,
            );
            await repo.deferTask(
              taskId: future.id,
              targetPeriodKey: '2027-01-05',
            );
            await _create(
              repo,
              '普通任务',
              Granularity.day,
              '2027-01-04',
              parentId: source.id,
            );
          },
        );
        final scope = data.scope;
        final folds = scope.read(collapsedTreeNodeIdsProvider.notifier);
        folds.toggle(source.id);
        await tester.pumpAndSettle();
        Future<void> filter(String value) async {
          if (mobile) await _tap(tester, _key('mobile_tree_filter'));
          await _tap(
            tester,
            _key('${mobile ? 'mobile_' : ''}tree_filter_$value'),
          );
        }

        await filter('deferred');
        expect(tester.widget<Text>(_key('tree_match_count')).data, '1');
        expect(scope.read(collapsedTreeNodeIdsProvider), isEmpty);
        expect(_key('tree_deferred_date'), findsOneWidget);
        if (!mobile) {
          expect(find.text('原父任务'), findsOneWidget);
          expect(find.text('顺延自 01/02'), findsOneWidget);
          expect(_key('task_overdue_${source.id}'), findsOneWidget);
          expect(_key('task_overdue_${goal.id}'), findsNothing);
          expect(_key('task_deferred_${goal.id}'), findsOneWidget);
          expect(_key('task_deferred_${future.id}'), findsNothing);
        }
        scope
            .read(treeOverviewModeProvider.notifier)
            .select(TreeOverviewMode.list);
        await tester.pumpAndSettle();
        expect(find.text('原父任务'), findsOneWidget);
        expect(find.text('本日顺延'), findsOneWidget);
        expect(find.text('次日顺延'), findsNothing);
        expect(find.text('普通任务'), findsNothing);
        expect(find.textContaining('来自 2027-01-02'), findsOneWidget);
        folds.toggle(source.id);
        await tester.pumpAndSettle();
        expect(find.text('本日顺延'), findsNothing);
        await _tap(tester, _key('tree_deferred_date'));
        await _tap(tester, _key('mini_cal_day_2027-01-05'));
        expect(scope.read(collapsedTreeNodeIdsProvider), isEmpty);
        expect(find.text('次日顺延'), findsOneWidget);
        expect(find.text('本日顺延'), findsNothing);
        await filter('overdue');
        expect(tester.widget<Text>(_key('tree_match_count')).data, '1');
        expect(find.text('原父任务'), findsOneWidget);
        expect(find.text('次日顺延'), findsNothing);
        expect(find.text('本日顺延'), findsNothing);
        await filter('all');
        expect(scope.read(collapsedTreeNodeIdsProvider), contains(source.id));
        expect((await data.repo.getById(goal.id))!.parentId, source.id);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
