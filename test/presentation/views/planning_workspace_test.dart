import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/views/planning_preview/calendar_history.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';
import 'package:plantree/presentation/views/tree_review/tree_review_view.dart';

void main() {
  late AppDatabase db;
  late LocalPlanningRepository plans;
  late LocalTaskRepository tasks;
  late LocalSettingsRepository settings;
  final today = DateTime(2026, 12, 31, 9);

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    plans = LocalPlanningRepository(db, clock: () => today);
    await plans.saveGoal(title: '隔离工作区');
    tasks = LocalTaskRepository(db, clockUtc: () => today.toUtc());
    settings = LocalSettingsRepository(db);
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> mount(WidgetTester t, {required bool phone}) async {
    t.view.physicalSize = phone ? const Size(390, 780) : const Size(1280, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            NoopDesktopLifecycleService(),
          ),
          planningRepositoryProvider.overrideWithValue(plans),
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(settings),
          localClockProvider.overrideWithValue(() => today),
        ],
        child: phone
            ? MaterialApp(
                theme: AppTheme.crispLight().copyWith(
                  platform: TargetPlatform.android,
                ),
                home: const MobileWorkspace(
                  platformSettings: SizedBox.shrink(),
                ),
              )
            : const PlanTreeApp(),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target.first);
    await t.pumpAndSettle();
    await t.tap(target.first);
    await t.pumpAndSettle();
  }

  Future<void> openTree(WidgetTester t, {required bool phone}) async {
    await mount(t, phone: phone);
    final ref = ProviderScope.containerOf(
      t.element(find.byType(PlanningCalendar)),
      listen: false,
    );
    ref.read(shellNavigationProvider.notifier).select(AppSection.treeReview);
    await t.pumpAndSettle();
  }

  testWidgets('phone rotation keeps the current month and usable controls', (
    t,
  ) async {
    await tasks.createTask(
      const CreateTaskInput(
        title: '横屏工作区',
        granularity: Granularity.day,
        periodKey: '2026-12-31',
      ),
    );
    await openTree(t, phone: true);
    await tap(t, find.text('按时间'));
    for (final size in const [
      Size(320, 568),
      Size(780, 360),
      Size(680, 320),
      Size(390, 780),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('2026-12'), findsWidgets);
      final goal = t.getCenter(find.text('按目标'));
      final time = t.getCenter(find.text('2026-12').first);
      if (size.width == 780) {
        expect(time.dy, closeTo(goal.dy, 4));
      } else {
        expect(time.dy, greaterThan(goal.dy));
      }
      expect(t.getSize(find.byTooltip('放大')).height, greaterThanOrEqualTo(44));
    }
    await tap(t, find.byTooltip('切换到列表'));
    expect(find.text('横屏工作区'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('hidden weekly tasks stay on both trees and use period details', (
    t,
  ) async {
    await settings.setViewEnabled(Granularity.week, false);
    final task = await tasks.createTask(
      const CreateTaskInput(
        title: '隐藏的周视图',
        granularity: Granularity.week,
        periodKey: '2026-W53',
      ),
    );
    await openTree(t, phone: false);
    await tap(t, find.byTooltip('切换到列表'));
    expect(find.textContaining('视图已隐藏'), findsOneWidget);
    await tap(t, find.text('按时间'));
    expect(find.textContaining('视图已隐藏'), findsOneWidget);
    await tap(t, key('open-task:${task.id}'));
    await tap(t, find.text('在日历查看'));
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('隐藏的周视图'), findsWidgets);
    await t.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a passive workspace update keeps the zoomed canvas in place', (
    t,
  ) async {
    await tasks.createTask(
      const CreateTaskInput(
        title: '现有安排',
        granularity: Granularity.day,
        periodKey: '2026-12-31',
      ),
    );
    await openTree(t, phone: false);
    try {
      final viewer = t.widget<InteractiveViewer>(
        find.byType(InteractiveViewer),
      );
      final camera = viewer.transformationController!;
      final initial = camera.value.clone();
      await tap(t, find.byTooltip('放大'));
      final zoomed = camera.value.clone();
      expect(
        zoomed.getMaxScaleOnAxis(),
        greaterThan(initial.getMaxScaleOnAxis()),
      );
      await tasks.createTask(
        const CreateTaskInput(
          title: '另一端新增',
          granularity: Granularity.day,
          periodKey: '2026-12-31',
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('2 项任务'), findsOneWidget);
      expect(camera.value, zoomed);
      await tap(t, find.byTooltip('适合屏幕'));
      expect(camera.value, isNot(zoomed));
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  Future<void> drag(
    WidgetTester t,
    Finder source,
    Finder target, {
    bool phone = false,
  }) async {
    final gesture = await t.startGesture(
      t.getCenter(source),
      kind: phone ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
    );
    if (phone) {
      await t.pump(const Duration(milliseconds: 350));
    } else {
      // A real mouse may send several small events before exceeding drag slop.
      for (var step = 0; step < 12; step++) {
        await gesture.moveBy(const Offset(1, 0));
        await t.pump(const Duration(milliseconds: 8));
      }
    }
    await gesture.moveTo(t.getCenter(target));
    await t.pump();
    await gesture.up();
    await t.pumpAndSettle();
  }

  for (final phone in [false, true]) {
    testWidgets(
      'goal drop only changes parent after confirmation, phone=$phone',
      (t) async {
        final goal = (await plans.loadCurrent()).goals.values.single;
        final item = await tasks.createTask(
          const CreateTaskInput(
            title: '独立报销',
            granularity: Granularity.week,
            periodKey: '2026-W53',
          ),
        );
        await openTree(t, phone: phone);
        try {
          final source = key('open-task:${item.id}');
          final target = key('open-goal:${goal.id}');
          await drag(t, source, target, phone: phone);
          expect(find.text('确认改挂'), findsOneWidget);
          await tap(t, find.text('取消'));
          expect((await tasks.getById(item.id))!.goalId, isNull);
          await drag(t, source, target, phone: phone);
          await tap(t, find.text('确认改挂'));
          final changed = (await tasks.getById(item.id))!;
          expect(changed.goalId, goal.id);
          expect(changed.periodKey, item.periodKey);
          expect(
            (await plans.loadHistory(item.id)).events.last.action,
            'reparent',
          );
          expect(t.takeException(), isNull);
        } finally {
          await t.pumpWidget(const SizedBox.shrink());
        }
      },
      variant: TargetPlatformVariant.only(
        phone ? TargetPlatform.android : TargetPlatform.windows,
      ),
    );
  }

  testWidgets(
    'time-tree drag checks overlap, preserves goal and records a single reschedule',
    (t) async {
      final goal = (await plans.loadCurrent()).goals.values.single;
      final task = await tasks.createTask(
        CreateTaskInput(
          title: '保留归属',
          granularity: Granularity.day,
          periodKey: '2026-12-30',
          goalId: goal.id,
          startMinute: 480,
          endMinute: 510,
        ),
      );
      await tasks.createTask(
        const CreateTaskInput(
          title: '已有排期',
          granularity: Granularity.day,
          periodKey: '2026-12-31',
          startMinute: 480,
          endMinute: 510,
        ),
      );
      await openTree(t, phone: false);
      await tap(t, find.text('按时间'));
      await tap(t, find.byTooltip('切换到列表'));
      Future<void> attempt() async {
        await drag(
          t,
          key('open-task:${task.id}'),
          key('open-period:2026-12-31'),
        );
        await tap(t, find.text('确认改期'));
        expect(find.text('日程重叠'), findsOneWidget);
      }

      await attempt();
      await tap(t, find.text('返回调整'));
      expect((await tasks.getById(task.id))!.periodKey, task.periodKey);
      await attempt();
      await tap(t, find.text('仍然保存'));
      final after = await plans.loadHistory(task.id);
      expect(after.tasks[task.id]!.goalId, goal.id);
      expect(after.tasks[task.id]!.deferCount, 0);
      expect(after.history.single.destination, '2026-12-31');
      expect(after.history.single.action, 'reschedule');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('secondary click creates directly in the chosen calendar scale', (
    t,
  ) async {
    await openTree(t, phone: false);
    final canvas = find.byType(InteractiveViewer).first;
    await t.tapAt(
      t.getTopLeft(canvas) + const Offset(45, 40),
      buttons: kSecondaryMouseButton,
    );
    await t.pumpAndSettle();
    for (final scale in Granularity.values) {
      expect(find.text('新建${scale.label}任务'), findsOneWidget);
    }
    await tap(t, find.text('新建月任务'));
    await t.enterText(key('planning-title'), '月安排');
    await t.pumpAndSettle();
    await tap(t, find.text('创建'));
    final created = (await tasks.getAllLive()).single;
    expect(created.periodKey, '2026-12');
    expect(created.granularity, Granularity.month);
    await t.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  Future<String> moved() async {
    final task = await tasks.createTask(
      const CreateTaskInput(
        title: '跨年复盘',
        granularity: Granularity.day,
        periodKey: '2026-12-31',
      ),
    );
    await tasks.deferTask(taskId: task.id, targetPeriodKey: '2027-01-01');
    return task.id;
  }

  for (final phone in [false, true]) {
    testWidgets(
      'calendar visit locates the current task and its real day, phone=$phone',
      (t) async {
        final id = await moved();
        final visit = (await plans.loadHistory(id)).history.single;
        await mount(t, phone: phone);
        final ref = ProviderScope.containerOf(
          t.element(find.byType(PlanningCalendar)),
          listen: false,
        );
        expect(find.text('跨年复盘'), findsNothing);
        await tap(t, key('calendar-history-toggle'));
        await tap(t, key('calendar-visit-${visit.id}'));
        expect(find.byType(PreviewWorkspace), findsOneWidget);
        expect(find.text('按时间'), findsOneWidget);
        if (phone) await tap(t, find.byTooltip('节点详情'));
        expect(find.text('历史安排 · 只读'), findsOneWidget);
        expect(find.text('标记完成'), findsNothing);
        expect(find.text('查看操作记录（2）'), findsOneWidget);
        await tap(t, find.text('定位当前安排'));
        expect(find.text('2027-01'), findsWidgets);
        if (phone) await tap(t, find.byTooltip('节点详情'));
        await tap(t, find.text('在日历查看'));
        expect(ref.read(shellNavigationProvider), AppSection.day);
        expect(ref.read(selectedDateProvider), DateTime(2027, 1, 1));
        expect((await tasks.getAllLive()).single.id, id);
        expect((await plans.loadHistory(id)).events, hasLength(2));
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'default dual tree can edit actual calendar data, filter and switch back',
    (t) async {
      final id = await moved();
      await mount(t, phone: false);
      final ref = ProviderScope.containerOf(
        t.element(find.byType(PlanningCalendar)),
        listen: false,
      );
      ref.read(shellNavigationProvider.notifier).select(AppSection.treeReview);
      await t.pumpAndSettle();
      expect(find.byType(PreviewWorkspace), findsOneWidget);
      expect(find.text('样例'), findsNothing);
      expect(find.text('切换数据'), findsNothing);
      await tap(t, find.byTooltip('切换到列表'));
      await tap(t, key('open-task:$id'));
      await tap(t, find.text('标记完成'));
      expect((await tasks.getById(id))!.isDone, isTrue);
      await tap(t, find.byTooltip('筛选任务'));
      await tap(t, find.text('仅待办'));
      expect(find.text('未找到匹配任务 · 清除筛选'), findsOneWidget);
      await tap(t, find.text('所选任务已隐藏 · 临时显示'));
      expect(key('open-task:$id'), findsOneWidget);
      expect(find.text('仅待办 · 0 项任务'), findsOneWidget);
      await tap(t, find.text('按时间'));
      expect(find.text('2027-01'), findsWidgets);
      expect(key('open-task:$id'), findsOneWidget);
      await tap(t, find.text('临时显示中 · 恢复筛选'));
      expect(key('open-task:$id'), findsNothing);
      await tap(t, find.text('未找到匹配任务 · 清除筛选'));
      await tap(t, find.byTooltip('切换到原树图'));
      expect(find.byType(TreeReviewView), findsOneWidget);
      await tap(t, find.text('返回双树'));
      expect(find.byType(PreviewWorkspace), findsOneWidget);
      expect(ref.read(planningNavigationProvider).classic, isFalse);
      await tasks.createTask(
        const CreateTaskInput(
          title: '另一端的修改',
          granularity: Granularity.year,
          periodKey: '2027',
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('切换到列表'));
      expect(find.text('另一端的修改'), findsWidgets);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
