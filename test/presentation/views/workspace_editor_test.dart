import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kMiddleMouseButton, kSecondaryMouseButton;
import 'package:flutter/services.dart';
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
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/views/planning_preview/calendar_history.dart';
import 'package:plantree/presentation/widgets/linear_surface_button.dart';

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

  Future<void> doubleTap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target.first);
    await t.pumpAndSettle();
    final point = t.getCenter(target.first);
    // The editor measures real elapsed time. Render the selection frame
    // after both clicks so a slow test runner cannot delay the second one.
    for (var i = 0; i < 2; i++) {
      final gesture = await t.startGesture(
        point,
        kind: PointerDeviceKind.mouse,
      );
      await gesture.up();
    }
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

  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  Future<TaskItem> add(
    String title, {
    String? parent,
    String? note,
    Granularity scale = Granularity.day,
  }) => plans.createTask(
    CreateTaskInput(
      title: title,
      parentId: parent,
      note: note,
      granularity: scale,
      periodKey: scale.periodKeyForDate(today),
    ),
  );

  Finder card(TaskItem t) => key('open-task:${t.id}');
  Future<void> press(
    WidgetTester t,
    LogicalKeyboardKey logical, {
    bool ctrl = false,
  }) async {
    if (ctrl) await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(logical);
    if (ctrl) await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
  }

  Future<void> background(WidgetTester t) async {
    await t.tapAt(
      t.getTopLeft(find.byType(InteractiveViewer)) + const Offset(8, 8),
    );
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  testWidgets(
    'marquee uses camera coordinates, extends with Shift and toggles with Ctrl',
    (t) async {
      final a = await add('甲'), b = await add('乙'), d = await add('丙');
      await openTree(t, phone: false);
      try {
        await tap(t, find.byTooltip('缩小'));
        await tap(t, find.byTooltip('缩小'));
        await background(t);
        await press(t, LogicalKeyboardKey.keyV);
        expect(find.text('请选择任务'), findsOneWidget);
        final start = t.getTopLeft(card(a)) - const Offset(5, 3);
        final end = t.getBottomRight(card(b)) + const Offset(5, 2);
        final drag = await t.startGesture(start, kind: PointerDeviceKind.mouse);
        await drag.moveTo(end);
        await t.pump();
        expect(key('workspace-marquee'), findsOneWidget);
        await drag.up();
        await t.pumpAndSettle();
        expect(find.text('已选 2 项'), findsOneWidget);
        await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await t.tap(card(d));
        await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await t.pumpAndSettle();
        expect(find.text('已选 3 项'), findsOneWidget);
        await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await t.tap(card(b));
        await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await t.pumpAndSettle();
        expect(find.text('已选 2 项'), findsOneWidget);
        await press(t, LogicalKeyboardKey.escape);
        expect(find.text('已选 2 项'), findsNothing);
        expect((await plans.load()).events, hasLength(3));
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'inline edit protects typing, Enter commits and undo/redo work only on canvas',
    (t) async {
      final task = await add('改前');
      await openTree(t, phone: false);
      try {
        await press(t, LogicalKeyboardKey.keyV);
        expect(find.text('请选择任务'), findsNothing);
        await doubleTap(t, card(task));
        final title = key('workspace-inline-title');
        expect(title, findsOneWidget);
        await press(t, LogicalKeyboardKey.keyN);
        await press(t, LogicalKeyboardKey.keyV);
        expect(key('planning-title'), findsNothing);
        expect(find.text('请选择任务'), findsNothing);
        await t.enterText(title, '原位修改');
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pumpAndSettle();
        expect((await tasks.getById(task.id))!.title, '原位修改');
        await background(t);
        await press(t, LogicalKeyboardKey.keyZ, ctrl: true);
        expect((await tasks.getById(task.id))!.title, '改前');
        await press(t, LogicalKeyboardKey.keyY, ctrl: true);
        expect((await tasks.getById(task.id))!.title, '原位修改');
        await press(t, LogicalKeyboardKey.keyF, ctrl: true);
        expect(key('workspace-search'), findsOneWidget);
        await t.enterText(key('workspace-search'), '原位');
        await press(t, LogicalKeyboardKey.keyN);
        expect(key('planning-title'), findsNothing);
        await tap(t, key('result-task:${task.id}'));
        expect(find.text('当前安排'), findsOneWidget);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  for (final phone in [false, true]) {
    testWidgets(
      'two tasks preview a date shift, cancel and undo/redo as one, phone=$phone',
      (t) async {
        final a = await add('任务一'), b = await add('任务二');
        await openTree(t, phone: phone);
        try {
          if (phone) await tap(t, find.byTooltip('切换到列表'));
          await tap(t, key('workspace-multi'));
          await tap(t, card(a));
          await tap(t, card(b));
          expect(find.text('已选 2 项'), findsOneWidget);
          expect(find.text('当前安排'), findsNothing);
          Future<void> preview() async {
            await tap(t, find.byTooltip('批量改期'));
            await tap(t, find.text('各推后一期'));
            expect(find.text('改期预览'), findsOneWidget);
            expect(
              find.textContaining('2026-12-31 → 2027-01-01'),
              findsNWidgets(2),
            );
          }

          await preview();
          await tap(t, find.text('取消'));
          expect(find.text('已选 2 项'), findsOneWidget);
          expect((await tasks.getById(a.id))!.periodKey, a.periodKey);
          await preview();
          await tap(t, find.text('确认改期'));
          expect((await tasks.getById(a.id))!.periodKey, '2027-01-01');
          expect((await tasks.getById(b.id))!.periodKey, '2027-01-01');
          await tap(t, find.byTooltip('撤销'));
          expect((await tasks.getById(a.id))!.periodKey, a.periodKey);
          expect((await tasks.getById(b.id))!.periodKey, b.periodKey);
          await tap(t, find.byTooltip('重做'));
          expect((await tasks.getById(a.id))!.periodKey, '2027-01-01');
          expect((await tasks.getById(b.id))!.periodKey, '2027-01-01');
          expect(t.takeException(), isNull);
        } finally {
          await close(t);
        }
      },
      variant: phone
          ? TargetPlatformVariant.only(TargetPlatform.android)
          : windows,
    );
  }

  testWidgets(
    'middle and secondary pan over a task without opening a menu or writing',
    (t) async {
      final item = await add('拖动画布');
      await openTree(t, phone: false);
      try {
        final camera = t
            .widget<InteractiveViewer>(find.byType(InteractiveViewer))
            .transformationController!;
        for (final button in [kMiddleMouseButton, kSecondaryMouseButton]) {
          final pos = camera.value.entry(0, 3);
          final gesture = await t.startGesture(
            t.getCenter(card(item)),
            kind: PointerDeviceKind.mouse,
            buttons: button,
          );
          await gesture.moveBy(const Offset(38, 10));
          await t.pump();
          await gesture.up();
          await t.pumpAndSettle();
          expect(camera.value.entry(0, 3) - pos, closeTo(38, .01));
          expect(find.text('修改标题'), findsNothing);
          expect(find.text('新建日任务'), findsNothing);
        }
        await press(t, LogicalKeyboardKey.home);
        await t.tap(card(item), buttons: kSecondaryMouseButton);
        await t.pumpAndSettle();
        await tap(t, find.text('修改标题'));
        await t.enterText(key('workspace-inline-title'), '先不保存');
        await press(t, LogicalKeyboardKey.escape);
        expect(key('workspace-inline-title'), findsNothing);
        expect((await tasks.getById(item.id))!.title, item.title);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'Tab and Enter open related editors, preserve period and parent, and allow skipping levels',
    (t) async {
      final parent = await add('周复盘', scale: Granularity.week);
      final first = await add('阅读', parent: parent.id);
      await openTree(t, phone: false);
      try {
        await tap(t, card(first));
        await press(t, LogicalKeyboardKey.enter);
        expect(find.text('添加同级任务'), findsOneWidget);
        await t.enterText(key('planning-title'), '同一周期');
        await t.pumpAndSettle();
        await tap(t, find.text('创建'));
        final sibling = (await tasks.getAllLive()).singleWhere(
          (e) => e.title == '同一周期',
        );
        expect(sibling.periodKey, first.periodKey);
        expect(sibling.parentId, parent.id);
        await tap(t, card(parent));
        await press(t, LogicalKeyboardKey.tab);
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('添加下级任务'),
          ),
          findsOneWidget,
        );
        await t.enterText(key('planning-title'), '下级');
        await t.pumpAndSettle();
        await tap(t, find.text('创建'));
        final child = (await tasks.getAllLive()).singleWhere(
          (e) => e.title == '下级',
        );
        expect(child.parentId, parent.id);
        expect(child.granularity, Granularity.day);
        await background(t);
        await press(t, LogicalKeyboardKey.keyN);
        expect(key('planning-title'), findsOneWidget);
        await press(t, LogicalKeyboardKey.keyD);
        expect(find.byType(Dialog), findsOneWidget);
        await tap(t, find.text('取消'));
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'selection move uses search, preserves tree and refuses a stale undo',
    (t) async {
      final parent = await add('周复盘', scale: Granularity.week);
      final child = await add('阅读', parent: parent.id);
      final goal = (await plans.loadCurrent()).goals.values.single;
      await openTree(t, phone: false);
      try {
        await tap(t, key('workspace-multi'));
        await tap(t, card(parent));
        await tap(t, card(child));
        await press(t, LogicalKeyboardKey.keyL);
        await t.enterText(key('planning-parent-search'), '隔离');
        expect(find.text('已选 2 项'), findsOneWidget);
        await t.pumpAndSettle();
        final dialog = find.byType(Dialog);
        await tap(t, find.descendant(of: dialog, matching: find.text('隔离工作区')));
        expect(find.text('改挂预览'), findsOneWidget);
        expect(find.textContaining('已选 2 项 · 将写入 1 项'), findsOneWidget);
        expect(find.textContaining('另有 1 项下级'), findsOneWidget);
        await tap(t, find.text('确认改挂'));
        expect((await tasks.getById(parent.id))!.goalId, goal.id);
        expect((await tasks.getById(child.id))!.parentId, parent.id);
        await tasks.updateTask(
          UpdateTaskInput(taskId: child.id, title: '另一台设备修改'),
        );
        await t.pumpAndSettle();
        await tap(t, find.byTooltip('撤销'));
        expect(find.textContaining('整批未修改'), findsOneWidget);
        expect((await tasks.getById(parent.id))!.goalId, goal.id);
        expect((await tasks.getById(child.id))!.title, '另一台设备修改');
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets('sort preview and calendar order agree, undo is all-or-nothing', (
    t,
  ) async {
    final a = await add('甲'), b = await add('乙'), c = await add('丙');
    await openTree(t, phone: false);
    try {
      await tap(t, key('workspace-multi'));
      await tap(t, card(c));
      await tap(t, card(b));
      await tap(t, find.byTooltip('批量排序'));
      await tap(t, find.text('移到最前'));
      expect(find.textContaining('第 2 位 → 第 1 位'), findsOneWidget);
      await tap(t, find.text('确认排序'));
      final after = await plans.loadCurrent();
      expect(
        after.tasks[b.id]!.sortOrder,
        lessThan(after.tasks[c.id]!.sortOrder),
      );
      expect(
        after.tasks[c.id]!.sortOrder,
        lessThan(after.tasks[a.id]!.sortOrder),
      );
      await tap(t, find.byTooltip('撤销'));
      expect((await tasks.getById(c.id))!.sortOrder, c.sortOrder);
      expect((await plans.load()).events, hasLength(3));
    } finally {
      await close(t);
    }
  }, variant: windows);

  testWidgets(
    'archive and collapsed branches are searchable from time view, dialog keeps typing focus',
    (t) async {
      final parent = await add('周复盘', scale: Granularity.week);
      final child = await add('读书', parent: parent.id, note: '查找这段备注');
      await openTree(t, phone: false);
      try {
        await tap(t, key('fold-task:${parent.id}'));
        expect(card(child), findsNothing);
        await tap(t, find.byTooltip('搜索定位'));
        await t.enterText(key('workspace-search'), '查找 备注');
        await t.pumpAndSettle();
        await tap(t, key('result-task:${child.id}'));
        expect(card(child), findsOneWidget);
        await tap(t, find.text('按时间'));
        await tap(t, find.byTooltip('搜索定位'));
        final goal = (await plans.loadCurrent()).goals.values.single;
        await t.enterText(key('workspace-search'), '隔离');
        await t.pumpAndSettle();
        await tap(t, key('result-goal:${goal.id}'));
        expect(key('open-goal:${goal.id}'), findsOneWidget);
        expect(find.text('2026-12'), findsNothing);
        await tap(t, find.text('编辑'));
        await t.enterText(key('planning-title'), '改名目标');
        await t.enterText(key('planning-note'), '刚加的备注');
        await t.pumpAndSettle();
        await tap(t, find.text('保存'));
        expect((await plans.loadCurrent()).goals[goal.id]!.note, '刚加的备注');
        await tap(t, find.byTooltip('撤销'));
        expect((await plans.loadCurrent()).goals[goal.id]!.note, isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'multi-select ignores buckets and past occurrences, keeps phone panning and exits cleanly',
    (t) async {
      final initial = await add('按时间选');
      await tasks.deferTask(taskId: initial.id, targetPeriodKey: '2027-01-01');
      await openTree(t, phone: true);
      try {
        await tap(t, find.text('按时间'));
        await tap(t, find.byTooltip('切换到列表'));
        await tap(t, find.byTooltip('显示历史安排'));
        await tap(t, key('workspace-multi'));
        final record = (await plans.loadHistory(initial.id)).history.single;
        await tap(t, key('open-record:${record.id}'));
        expect(find.text('请选择任务'), findsOneWidget);
        expect(find.text('多选只适用于当前任务。'), findsOneWidget);
        for (final size in const [
          Size(320, 568),
          Size(680, 320),
          Size(390, 780),
        ]) {
          t.view.physicalSize = size;
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          expect(find.byTooltip('批量改挂'), findsOneWidget);
        }
        await tap(t, find.byTooltip('结束多选'));
        expect(find.byTooltip('批量改挂'), findsNothing);
        expect((await tasks.getById(initial.id))!.periodKey, '2027-01-01');
      } finally {
        await close(t);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'entering multi-select keeps the phone camera, search restores readable zoom',
    (t) async {
      final task = await add('定位当前安排');
      await openTree(t, phone: true);
      try {
        await tap(t, find.text('按时间'));
        final camera = t
            .widget<InteractiveViewer>(find.byType(InteractiveViewer))
            .transformationController!;
        for (var i = 0; i < 4; i++) {
          await tap(t, find.byTooltip('缩小'));
        }
        final before = camera.value.clone();
        expect(before.getMaxScaleOnAxis(), lessThan(.6));
        await tap(t, key('workspace-multi'));
        expect(camera.value, before);
        await tap(t, find.byTooltip('结束多选'));
        expect(camera.value, before);
        await tap(t, find.byTooltip('搜索定位'));
        await tap(t, key('result-task:${task.id}'));
        expect(camera.value.getMaxScaleOnAxis(), greaterThan(.65));
        expect(card(task).hitTestable(), findsOneWidget);
      } finally {
        await close(t);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'landscape search keeps results above the keyboard and lets the user choose a match',
    (t) async {
      final first = await add('定位甲');
      final other = await add('定位乙');
      await openTree(t, phone: true);
      addTearDown(t.view.resetViewInsets);
      try {
        t.view.physicalSize = const Size(860, 390);
        await t.pumpAndSettle();
        await tap(t, find.byTooltip('搜索定位'));
        final field = key('workspace-search');
        await t.enterText(field, '定位');
        t.view.viewInsets = const FakeViewPadding(bottom: 264);
        await t.pumpAndSettle();
        final result = key('result-task:${first.id}');
        expect(result.hitTestable(), findsOneWidget);
        expect(t.getBottomRight(result).dy, lessThanOrEqualTo(390 - 264));
        expect(
          t
              .widget<EditableText>(
                find.descendant(of: field, matching: find.byType(EditableText)),
              )
              .controller
              .text,
          '定位',
        );

        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        expect(t.testTextInput.isVisible, isFalse);
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        await tap(t, key('result-task:${other.id}'));
        expect(field, findsNothing);
        expect(card(other).hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'compact tabs and batch actions remain touchable after an edit and rotation',
    (t) async {
      final a = await add('周末计划'), b = await add('月末复核');
      await openTree(t, phone: true);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      Future<void> resize(Size size, {double scale = 1}) async {
        t.view.physicalSize = size;
        t.platformDispatcher.textScaleFactorTestValue = scale;
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      void checkTarget(Finder finder) {
        final rect = t.getRect(finder);
        expect(rect.width, greaterThanOrEqualTo(44), reason: '$finder $rect');
        expect(rect.height, greaterThanOrEqualTo(44), reason: '$finder $rect');
        expect(finder.hitTestable(), findsOneWidget);
      }

      try {
        await tap(t, key('workspace-multi'));
        await tap(t, card(a));
        await tap(t, card(b));
        await resize(const Size(320, 568), scale: 1.6);
        for (final action in ['改挂', '改期', '顺延', '排序']) {
          checkTarget(find.byTooltip('批量$action'));
        }
        await tap(t, find.byTooltip('批量改期'));
        await tap(t, find.text('各推后一期'));
        await resize(const Size(680, 320), scale: 1.6);
        expect(find.text('改期预览'), findsOneWidget);
        checkTarget(
          find.ancestor(
            of: find.text('确认改期'),
            matching: find.byType(LinearSurfaceButton),
          ),
        );
        await tap(t, find.text('确认改期'));
        for (final size in const [
          Size(320, 568),
          Size(390, 780),
          Size(680, 320),
          Size(780, 360),
        ]) {
          await resize(size);
          for (final view in ['time', 'goal']) {
            await tap(t, key('workspace-tab-$view'));
            for (final tab in ['goal', 'time']) {
              checkTarget(key('workspace-tab-$tab'));
            }
            checkTarget(key('workspace-branches'));
            checkTarget(key('workspace-multi'));
            checkTarget(find.byTooltip('撤销'));
            checkTarget(find.byTooltip('搜索定位'));
          }
        }
        await tap(t, find.byTooltip('撤销'));
        await resize(const Size(320, 568), scale: 1.6);
        checkTarget(find.byTooltip('重做'));
        for (final label in ['按目标', '按时间', '分支', '多选']) {
          expect(
            t.getSize(find.text(label)).height,
            lessThan(40),
            reason: label,
          );
        }
        await tap(t, find.byTooltip('重做'));
        expect((await tasks.getById(a.id))!.periodKey, '2027-01-01');
        expect((await tasks.getById(b.id))!.periodKey, '2027-01-01');
      } finally {
        await close(t);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Space pans from a node and Escape cancels a node drag before drop',
    (t) async {
      final first = await add('第一项');
      final parent = await add('可挂上级', scale: Granularity.month);
      await openTree(t, phone: false);
      try {
        final camera = t
            .widget<InteractiveViewer>(find.byType(InteractiveViewer))
            .transformationController!;
        await background(t);
        final before = camera.value.clone();
        await t.sendKeyDownEvent(LogicalKeyboardKey.space);
        await t.pumpAndSettle();
        final pan = await t.startGesture(
          t.getCenter(card(first)),
          kind: PointerDeviceKind.mouse,
        );
        await pan.moveBy(const Offset(12, 8));
        await t.pump();
        await pan.moveBy(const Offset(72, 20));
        await t.pump();
        await pan.up();
        await t.sendKeyUpEvent(LogicalKeyboardKey.space);
        await t.pumpAndSettle();
        expect(camera.value.entry(0, 3), greaterThan(before.entry(0, 3)));
        final start = t.getCenter(card(first));
        final target = t.getCenter(card(parent));
        final g = await t.startGesture(start, kind: PointerDeviceKind.mouse);
        await g.moveBy(const Offset(15, 0));
        await g.moveTo(target);
        await t.pump();
        expect(find.textContaining('改挂 · 第一项'), findsOneWidget);
        await press(t, LogicalKeyboardKey.escape);
        expect(find.textContaining('改挂 · 第一项'), findsNothing);
        await g.up();
        await t.pumpAndSettle();
        expect(find.text('确认改挂'), findsNothing);
        expect((await tasks.getById(first.id))!.parentId, isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'batch defer asks about final overlaps, cancels cleanly and can retry',
    (t) async {
      Future<TaskItem> scheduled(String date, String title) => plans.createTask(
        CreateTaskInput(
          title: title,
          granularity: Granularity.day,
          periodKey: date,
          startMinute: 570,
          endMinute: 630,
          remindOffsetMinutes: 5,
        ),
      );
      final a = await scheduled('2026-12-31', '汇报');
      final b = await add('另一个任务');
      await scheduled('2027-01-01', '已有日程');
      await openTree(t, phone: false);
      try {
        await tap(t, key('workspace-multi'));
        await tap(t, card(a));
        await tap(t, card(b));
        Future<void> go() async {
          await tap(t, find.byTooltip('批量顺延'));
          await tap(t, find.text('各顺延一期'));
          expect(find.textContaining('1 项提醒'), findsOneWidget);
          await tap(t, find.text('确认顺延'));
          expect(find.text('日程重叠'), findsOneWidget);
        }

        await go();
        await tap(t, find.text('返回调整'));
        expect((await tasks.getById(a.id))!.deferCount, 0);
        expect((await tasks.getById(b.id))!.periodKey, b.periodKey);
        expect(find.text('已选 2 项'), findsOneWidget);
        await go();
        await tap(t, find.text('仍然保存'));
        expect((await tasks.getById(a.id))!.deferCount, 1);
        expect((await tasks.getById(b.id))!.periodKey, '2027-01-01');
        await tap(t, find.byTooltip('撤销'));
        expect((await tasks.getById(a.id))!.periodKey, a.periodKey);
        expect((await tasks.getById(b.id))!.deferCount, 0);
        await tap(t, find.byTooltip('重做'));
        expect(find.text('日程重叠'), findsOneWidget);
        await tap(t, find.text('返回调整'));
        expect((await tasks.getById(a.id))!.deferCount, 0);
        expect((await tasks.getById(b.id))!.periodKey, b.periodKey);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );
}
