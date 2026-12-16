import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/canvas_board.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/views/planning_preview/preview_canvas.dart';
import 'package:plantree/presentation/views/planning_preview/preview_controller.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_tree.dart';

void main() {
  final today = DateTime(2026, 12, 31, 10);
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  late AppDatabase db;
  late LocalPlanningRepository plans;
  late TaskItem week, a, b;

  Future<TaskItem> add(String title, {TaskItem? parent}) {
    final scale = parent == null ? Granularity.week : Granularity.day;
    return plans.createTask(
      CreateTaskInput(
        title: title,
        parentId: parent?.id,
        granularity: scale,
        periodKey: scale.periodKeyForDate(today),
      ),
    );
  }

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    plans = LocalPlanningRepository(db, clock: () => today);
    week = await add('本周实验');
    a = await add('核对', parent: week);
    b = await add('汇总', parent: week);
  });

  Finder key(String id) => find.byKey(ValueKey(id));
  String id(TaskItem task) => 'task:${task.id}';
  Finder card(TaskItem task) => key('open-${id(task)}');
  Future<CanvasBoard> load([String key = 'goal']) => plans.layouts.load(key);
  WorkspaceTreeController controller(WidgetTester t) =>
      t.widget<PreviewCanvas>(find.byType(PreviewCanvas)).controller
          as WorkspaceTreeController;

  Future<void> mount(WidgetTester t, {bool phone = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = phone ? const Size(390, 800) : const Size(1400, 880);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoryProvider.overrideWithValue(plans),
          taskRepositoryProvider.overrideWithValue(LocalTaskRepository(db)),
          settingsRepositoryProvider.overrideWithValue(
            LocalSettingsRepository(db),
          ),
          localClockProvider.overrideWithValue(() => today),
        ],
        child: MaterialApp(
          theme: AppTheme.crispLight().copyWith(
            platform: phone ? TargetPlatform.android : TargetPlatform.windows,
          ),
          home: WorkspaceTree(classic: const SizedBox.shrink(), mobile: phone),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Future<void> shortcut(WidgetTester t, LogicalKeyboardKey key) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(key);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
  }

  TransformationController camera(WidgetTester t) => t
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!;

  Future<void> drag(
    WidgetTester t,
    Finder target,
    Offset by, {
    bool phone = false,
    bool escape = false,
  }) async {
    final start = t.getCenter(target);
    final pointer = await t.startGesture(
      start,
      kind: phone ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
    );
    await t.pump(Duration(milliseconds: phone ? 320 : 16));
    await pointer.moveTo(start + by * .4);
    await t.pump();
    await pointer.moveTo(start + by);
    await t.pump();
    if (escape) await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await pointer.up();
    await t.pumpAndSettle();
  }

  testWidgets(
    'a zoomed drag moves only the parent, even across the left boundary',
    (t) async {
      await mount(t);
      try {
        final data = await plans.exportBackup();
        expect(find.byTooltip('切换横纵布局'), findsOneWidget);
        expect((await load()).revision, 0);
        await tap(t, key('layout-free'));
        await tap(t, find.byTooltip('缩小'));
        await tap(t, find.byTooltip('缩小'));
        final first = await load();
        expect(first.free, isTrue);
        final before = t.getCenter(card(week));
        final child = t.getCenter(card(a));
        const delta = Offset(-260, -95);
        await drag(t, card(week), delta);
        final moved = await load();
        expect(moved.positions[id(week)]!.x, lessThan(0));
        expect(moved.positions[id(a)], first.positions[id(a)]);
        expect(moved.positions[id(b)], first.positions[id(b)]);
        expect(
          (t.getCenter(card(week)) - before - delta).distance,
          lessThan(.1),
        );
        expect((t.getCenter(card(a)) - child).distance, lessThan(.1));
        await tap(t, find.byTooltip('撤销移动节点'));
        expect((await load()).positions, first.positions);
        await tap(t, find.byTooltip('重做移动节点'));
        expect((await load()).positions, moved.positions);
        await tap(t, key('layout-auto'));
        expect((await load()).free, isFalse);
        expect(find.byTooltip('切换横纵布局'), findsOneWidget);
        await tap(t, key('layout-free'));
        expect((await load()).positions, moved.positions);
        expect(await plans.exportBackup(), data);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets('multi-drag skips locked cards and commits the others together', (
    t,
  ) async {
    await mount(t);
    try {
      await tap(t, key('layout-free'));
      await tap(t, card(a));
      await tap(t, key('layout-lock'));
      expect(key('locked-${id(a)}'), findsOneWidget);
      await tap(t, key('workspace-multi'));
      for (final item in [a, b, week]) {
        await tap(t, card(item));
      }
      final original = await load();
      await drag(t, card(b), const Offset(67, 57), escape: true);
      expect((await load()).revision, original.revision);
      await drag(t, card(b), const Offset(67, 57));
      final moved = await load();
      expect(moved.revision, original.revision + 1);
      expect(moved.positions[id(a)], original.positions[id(a)]);
      CanvasPlacement at(CanvasBoard board, TaskItem item) =>
          board.positions[id(item)]!;
      final dx = at(moved, week).x - at(original, week).x;
      expect(dx, greaterThan(40));
      expect(at(moved, b).x - at(original, b).x, closeTo(dx, .001));
      expect(
        at(moved, b).y - at(moved, week).y,
        closeTo(at(original, b).y - at(original, week).y, .001),
      );
      await tap(t, key('layout-lock'));
      expect((await load()).positions[id(b)]!.locked, isTrue);
      await tap(t, key('layout-lock'));
      expect((await load()).positions.values.any((p) => p.locked), isFalse);
    } finally {
      await close(t);
    }
  }, variant: windows);

  testWidgets(
    'a shared ISO week has separate goal, December and January layouts',
    (t) async {
      await mount(t);
      try {
        final before = await plans.exportBackup();
        await tap(t, key('layout-free'));
        await drag(t, card(week), const Offset(50, 60));
        final goal = await load();
        await tap(t, key('workspace-tab-time'));
        expect(controller(t).monthKey, '2026-12');
        expect(controller(t).layout.active, isFalse);
        await tap(t, key('layout-free'));
        await drag(t, card(week), const Offset(-42, -77));
        expect(find.text('确认改期'), findsNothing);
        await tap(t, key('layout-lock'));
        final dec = await load('time:2026-12');
        expect(dec.positions[id(week)]!.locked, isTrue);
        await tap(t, find.byTooltip('下个月'));
        expect(controller(t).layout.active, isFalse);
        await tap(t, key('layout-free'));
        await drag(t, card(week), const Offset(45, 68));
        final jan = await load('time:2027-01');
        expect(jan.positions[id(week)], isNot(dec.positions[id(week)]));
        await tap(t, find.byTooltip('上个月'));
        expect(controller(t).layout.board!.positions, dec.positions);
        expect(key('locked-${id(week)}'), findsOneWidget);
        await tap(t, key('workspace-tab-goal'));
        expect(controller(t).layout.board!.positions, goal.positions);
        await close(t);
        await mount(t);
        expect(controller(t).layout.active, isTrue);
        expect(controller(t).layout.board!.positions, goal.positions);
        await tap(t, key('workspace-tab-time'));
        expect(key('locked-${id(week)}'), findsOneWidget);
        expect(await plans.exportBackup(), before);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'folding, new tasks and a stale window preserve locally locked points',
    (t) async {
      await mount(t);
      try {
        await tap(t, key('layout-free'));
        await t.tap(card(a), buttons: kSecondaryMouseButton);
        await t.pumpAndSettle();
        await tap(t, find.text('锁定位置').last);
        final saved = await load();
        expect(saved.positions[id(a)]!.locked, isTrue);
        await tap(t, key('fold-${id(week)}'));
        expect(card(a), findsNothing);
        final extra = await add('第三个任务', parent: week);
        await t.pumpAndSettle();
        await tap(t, key('fold-${id(week)}'));
        expect(card(extra), findsOneWidget);
        expect(key('locked-${id(a)}'), findsOneWidget);
        expect((await load()).revision, saved.revision);
        await plans.layouts.save(saved, free: false);
        await drag(t, card(b), const Offset(46, 80));
        expect(key('layout-retry'), findsOneWidget);
        await tap(t, key('layout-retry'));
        expect(controller(t).layout.active, isFalse);
        await tap(t, key('layout-free'));
        expect((await load()).positions[id(a)], saved.positions[id(a)]);
        expect((await load()).positions.containsKey(id(extra)), isTrue);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'goals and tasks can move together without enabling a partial task edit',
    (t) async {
      final goal = await plans.saveGoal(title: '完成长期研究');
      final goalId = 'goal:${goal.id}';
      final before = await plans.exportBackup();
      await mount(t);
      try {
        final target = key('open-$goalId');
        await tap(t, key('workspace-multi'));
        await tap(t, target);
        expect(controller(t).editor.count, 0);
        await tap(t, key('workspace-multi'));
        ScaffoldMessenger.of(t.element(target)).removeCurrentSnackBar();
        await t.pumpAndSettle();
        await tap(t, key('layout-free'));
        await tap(t, key('workspace-multi'));
        await tap(t, card(week));
        expect(find.byTooltip('批量改挂'), findsOneWidget);
        await tap(t, target);
        final editor = controller(t).editor;
        expect(editor.nodeIds, {id(week), goalId});
        expect(editor.taskIds, isEmpty);
        expect(find.byTooltip('批量改挂'), findsNothing);
        expect(find.text('所选卡片'), findsOneWidget);
        final original = await load();
        await drag(t, target, const Offset(-79, 45));
        final moved = await load();
        final dx = moved.positions[goalId]!.x - original.positions[goalId]!.x;
        expect(dx, lessThan(-30));
        expect(
          moved.positions[id(week)]!.x - original.positions[id(week)]!.x,
          closeTo(dx, .001),
        );
        expect(moved.positions[id(a)], original.positions[id(a)]);
        await tap(t, key('layout-lock'));
        expect(key('locked-$goalId'), findsOneWidget);
        expect(key('locked-${id(week)}'), findsOneWidget);
        await tap(t, key('layout-auto'));
        expect(editor.multi, isFalse);
        expect(editor.nodeIds, isEmpty);
        expect(await plans.exportBackup(), before);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a historical card and its time bucket can move without changing history',
    (t) async {
      final tasks = LocalTaskRepository(db, clockUtc: () => today.toUtc());
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2027-01-01');
      final record = (await plans.loadHistory(a.id)).history.single;
      final oldId = 'record:${record.id}';
      const bucket = 'period:2026-W53';
      final before = await plans.exportBackup();
      await mount(t);
      try {
        await tap(t, key('workspace-tab-time'));
        await tap(t, key('layout-free'));
        await tap(t, key('open-$oldId'));
        expect(find.text('历史安排 · 只读'), findsOneWidget);
        await tap(t, key('workspace-multi'));
        await tap(t, key('open-$oldId'));
        await tap(t, key('open-$bucket'));
        await tap(t, card(week));
        expect(controller(t).editor.nodeIds, {oldId, bucket, id(week)});
        expect(find.byTooltip('批量改期'), findsNothing);
        final original = await load('time:2026-12');
        await drag(t, key('open-$bucket'), const Offset(-56, -82));
        final changed = await load('time:2026-12');
        for (final node in [oldId, bucket, id(week)]) {
          expect(
            changed.positions[node]!.y,
            lessThan(original.positions[node]!.y),
          );
        }
        await tap(t, key('layout-lock'));
        await tap(t, find.byTooltip('结束多选'));
        await tap(t, find.byTooltip('隐藏历史安排'));
        // Hiding a selected past occurrence follows its current arrangement.
        expect(controller(t).monthKey, '2027-01');
        expect(key('open-$oldId'), findsNothing);
        await tap(t, find.byTooltip('显示历史安排'));
        await tap(t, find.byTooltip('上个月'));
        expect(key('locked-$oldId'), findsOneWidget);
        expect(await plans.exportBackup(), before);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'Ctrl+Z and Ctrl+Y undo only the last layout action and never a stale task',
    (t) async {
      await mount(t);
      try {
        final c = controller(t);
        await c.editor.editContent(c.projection[id(week)]!, (
          title: '定稿实验记录',
          note: null,
          color: null,
        ));
        await t.pumpAndSettle();
        expect(c.editor.receipt, isNotNull);
        final updated = await plans.exportBackup();
        await tap(t, key('layout-free'));
        final first = await load();
        await drag(t, card(week), const Offset(0, -118));
        final saved = await load();
        expect(saved.positions, isNot(first.positions));
        expect(c.editor.receipt, isNull);
        await shortcut(t, LogicalKeyboardKey.keyZ);
        expect((await load()).positions, first.positions);
        await shortcut(t, LogicalKeyboardKey.keyY);
        expect((await load()).positions, saved.positions);
        await tap(t, key('workspace-tab-time'));
        expect(c.editor.canReverse, isFalse);
        c.editor.focus.requestFocus();
        await t.pump();
        await shortcut(t, LogicalKeyboardKey.keyZ);
        expect(await plans.exportBackup(), updated);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'moving over another card keeps the selected card on top and searchable',
    (t) async {
      await mount(t);
      try {
        await tap(t, key('layout-free'));
        final start = t.getCenter(card(a));
        final end = t.getCenter(card(b));
        await drag(t, card(a), end - start);
        expect((t.getCenter(card(a)) - end).distance, lessThan(.1));
        expect(card(a).hitTestable(), findsOneWidget);
        expect(card(b).hitTestable(), findsNothing);
        await tap(t, find.byTooltip('搜索定位'));
        await tap(t, key('result-${id(b)}'));
        expect(card(b).hitTestable(), findsOneWidget);
        await drag(t, card(b), const Offset(0, 135));
        expect(card(a).hitTestable(), findsOneWidget);
        expect(card(b).hitTestable(), findsOneWidget);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'rapid paging, list and classic retain the intended month and zoom',
    (t) async {
      await mount(t);
      try {
        await tap(t, key('workspace-tab-time'));
        await tap(t, key('layout-free'));
        await tap(t, find.byTooltip('缩小'));
        final dec = camera(t).value.clone();
        final c = controller(t);
        c.goToMonth(DateTime(2027, 1));
        c.goToMonth(DateTime(2027, 2));
        c.goToMonth(DateTime(2027, 1));
        await t.pumpAndSettle();
        expect(c.layout.board!.key, 'time:2027-01');
        expect(c.layout.active, isFalse);
        await tap(t, key('layout-free'));
        await tap(t, find.byTooltip('放大'));
        final jan = camera(t).value.clone();
        await tap(t, find.byTooltip('上个月'));
        expect(c.layout.board!.key, 'time:2026-12');
        expect(camera(t).value, dec);
        await tap(t, find.byTooltip('切换到列表'));
        expect(c.layout.active, isFalse);
        await tap(t, find.byTooltip('切换到树形图'));
        expect(c.layout.active, isTrue);
        await tap(t, key('workspace-tab-classic'));
        await tap(t, key('workspace-tab-time'));
        await tap(t, find.byTooltip('下个月'));
        expect(camera(t).value, jan);
        expect((await load('time:2027-02')).revision, 0);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a marquee selects a group in free mode and skips folded children',
    (t) async {
      await mount(t);
      try {
        await tap(t, key('layout-free'));
        await tap(t, key('fold-${id(week)}'));
        await tap(t, key('workspace-multi'));
        final first = t.getTopLeft(key('open-independent'));
        final last = t.getBottomRight(card(week));
        final box = await t.startGesture(
          first - const Offset(9, 12),
          kind: PointerDeviceKind.mouse,
        );
        await box.moveTo(last + const Offset(10, 12));
        await t.pump();
        expect(key('workspace-marquee'), findsOneWidget);
        await box.up();
        await t.pumpAndSettle();
        expect(controller(t).editor.nodeIds, {'independent', id(week)});
        final before = await load();
        await drag(t, card(week), const Offset(15, 80));
        final after = await load();
        for (final item in ['independent', id(week)]) {
          expect(
            after.positions[item]!.y,
            greaterThan(before.positions[item]!.y),
          );
        }
        await tap(t, key('fold-${id(week)}'));
        expect(card(a), findsOneWidget);
        expect(after.positions[id(a)], before.positions[id(a)]);
        expect(after.positions[id(b)], before.positions[id(b)]);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a refresh deleting a moving card cancels the entire group drag',
    (t) async {
      await mount(t);
      try {
        await tap(t, key('layout-free'));
        await tap(t, key('workspace-multi'));
        await tap(t, card(a));
        await tap(t, card(b));
        final before = await load();
        final c = controller(t);
        final drag = await t.startGesture(
          t.getCenter(card(a)),
          kind: PointerDeviceKind.mouse,
        );
        await drag.moveBy(const Offset(55, 42));
        await t.pump();
        expect(c.layout.motion.value!.ids, {id(a), id(b)});
        await plans.deleteTask(b);
        await t.pumpAndSettle();
        expect(c.layout.motion.value, isNull);
        await drag.moveBy(const Offset(16, 20));
        await drag.up();
        await t.pumpAndSettle();
        expect(c.editor.nodeIds, {id(a)});
        expect((await load()).revision, before.revision);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'portrait free layout starts with the same branches in view at reading size',
    (t) async {
      await mount(t, phone: true);
      try {
        final branch = [key('open-independent'), card(week), card(a), card(b)];
        await tap(t, key('layout-free'));
        expect(find.text('3 项任务\n长按移动'), findsOneWidget);
        final visible = t.getRect(key('workspace-canvas'));
        for (final item in branch) {
          final bounds = t.getRect(item);
          expect(visible.contains(bounds.topLeft), isTrue);
          expect(visible.contains(bounds.bottomRight), isTrue);
          expect(item.hitTestable(), findsOneWidget);
        }
        expect(camera(t).value.getMaxScaleOnAxis(), greaterThan(.7));
        final saved = await load();
        final original = saved.positions[id(week)]!;
        expect(saved.positions[id(a)]!.y, greaterThan(original.y));
        expect(saved.positions[id(b)]!.x, saved.positions[id(a)]!.x);
        await drag(t, card(week), const Offset(45, 0), phone: true);
        final moved = await load();
        expect(moved.positions[id(week)]!.x, greaterThan(original.x));
        expect(moved.positions[id(a)], saved.positions[id(a)]);
        t.view.physicalSize = const Size(800, 390);
        await t.pumpAndSettle();
        await tap(t, key('layout-auto'));
        await tap(t, key('layout-free'));
        expect((await load()).positions, moved.positions);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'a small hold drift and rotating during a touch drag leave the layout intact',
    (t) async {
      await mount(t, phone: true);
      try {
        await tap(t, key('layout-free'));
        await tap(t, find.byTooltip('适合屏幕'));
        final before = await load();
        await drag(t, card(week), const Offset(1, 2), phone: true);
        expect((await load()).revision, before.revision);
        final gesture = await t.startGesture(t.getCenter(card(week)));
        await t.pump(const Duration(milliseconds: 320));
        await gesture.moveBy(const Offset(0, 76));
        await t.pump();
        expect(controller(t).layout.motion.value, isNotNull);
        t.view.physicalSize = const Size(800, 390);
        await t.pumpAndSettle();
        expect(controller(t).layout.motion.value, isNull);
        await gesture.up();
        await t.pumpAndSettle();
        expect((await load()).revision, before.revision);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets('a second finger cancels a hold, and a pinch only changes zoom', (
    t,
  ) async {
    await mount(t, phone: true);
    try {
      await tap(t, key('layout-free'));
      await tap(t, find.byTooltip('适合屏幕'));
      final initial = await load();
      final center = t.getCenter(card(week));
      final first = await t.startGesture(center);
      await t.pump(const Duration(milliseconds: 320));
      await first.moveBy(const Offset(24, 16));
      await t.pump();
      expect(controller(t).layout.motion.value, isNotNull);
      final second = await t.startGesture(t.getCenter(card(a)));
      await t.pump();
      expect(controller(t).layout.motion.value, isNull);
      await first.moveBy(const Offset(-36, 0));
      await second.up();
      await first.up();
      await t.pumpAndSettle();
      expect((await load()).revision, initial.revision);
      expect(key('inspector-lock'), findsNothing);
      expect(find.byTooltip('适合屏幕').hitTestable(), findsOneWidget);
      final held = await t.startGesture(t.getCenter(card(a)));
      await t.pump(const Duration(milliseconds: 320));
      final fold = key('fold-${id(week)}');
      final touch = await t.startGesture(t.getCenter(fold));
      await held.up();
      await touch.up();
      await t.pumpAndSettle();
      expect(card(a), findsOneWidget);
      await tap(t, fold);
      expect(card(a), findsNothing);
      await tap(t, fold);
      expect(card(a), findsOneWidget);
      await tap(t, find.byTooltip('适合屏幕'));
      final zoom = camera(t).value.getMaxScaleOnAxis();
      final focus = t.getCenter(card(week));
      final left = await t.startGesture(focus - const Offset(25, 0));
      final right = await t.startGesture(focus + const Offset(25, 0));
      for (var i = 0; i < 5; i++) {
        await left.moveBy(const Offset(-9, 0));
        await right.moveBy(const Offset(9, 0));
        await t.pump(const Duration(milliseconds: 25));
      }
      await right.up();
      await left.up();
      await t.pumpAndSettle();
      expect(camera(t).value.getMaxScaleOnAxis(), greaterThan(zoom));
      expect((await load()).revision, initial.revision);
      await drag(t, card(week), const Offset(10, -39), phone: true);
      expect((await load()).revision, initial.revision + 1);
    } finally {
      await close(t);
    }
  }, variant: android);

  testWidgets(
    'narrow phones keep the mode switch and lock reachable with larger text',
    (t) async {
      await mount(t, phone: true);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      void checkTarget(Finder finder) {
        final rect = t.getRect(finder);
        expect(rect.width, greaterThanOrEqualTo(44), reason: '$finder $rect');
        expect(rect.height, greaterThanOrEqualTo(44), reason: '$finder $rect');
        expect(finder.hitTestable(), findsOneWidget);
      }

      try {
        for (final size in const [
          Size(320, 568),
          Size(360, 640),
          Size(390, 750),
          Size(740, 360),
        ]) {
          t.view.physicalSize = size;
          t.platformDispatcher.textScaleFactorTestValue = size.width == 320
              ? 1.6
              : 1;
          await t.pumpAndSettle();
          checkTarget(key('layout-free'));
          await tap(t, key('layout-free'));
          checkTarget(key('layout-auto'));
          checkTarget(key('layout-lock'));
          checkTarget(find.byTooltip('适合屏幕'));
          await tap(t, key('workspace-multi'));
          await tap(t, find.byTooltip('适合屏幕'));
          await tap(t, key('open-independent'));
          await tap(t, card(week));
          expect(controller(t).editor.count, 2);
          await tap(t, key('layout-lock'));
          expect(key('locked-independent'), findsOneWidget);
          await tap(t, key('layout-lock'));
          await tap(t, key('layout-auto'));
          expect(controller(t).layout.active, isFalse);
          expect(t.takeException(), isNull);
        }
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'touch swipe pans, holding moves, tap opens lock and rotation retains it',
    (t) async {
      await mount(t, phone: true);
      try {
        await tap(t, key('layout-free'));
        await tap(t, find.byTooltip('适合屏幕'));
        final initial = await load();
        final point = t.getCenter(card(week));
        await t.drag(card(week), const Offset(30, 47));
        await t.pumpAndSettle();
        expect(t.getCenter(card(week)), isNot(point));
        expect((await load()).revision, initial.revision);
        final start = t.getCenter(card(week));
        const delta = Offset(-48, -95);
        await drag(t, card(week), delta, phone: true);
        expect(
          (t.getCenter(card(week)) - start - delta).distance,
          lessThan(.1),
        );
        expect((await load()).revision, initial.revision + 1);
        await tap(t, card(week));
        await tap(t, key('inspector-lock'));
        final locked = await load();
        expect(locked.positions[id(week)]!.locked, isTrue);
        t.view.physicalSize = const Size(800, 390);
        await t.pumpAndSettle();
        await tap(t, find.byTooltip('适合屏幕'));
        expect(key('locked-${id(week)}'), findsOneWidget);
        await drag(t, card(week), const Offset(30, 50), phone: true);
        expect((await load()).revision, locked.revision);
        await tap(t, key('layout-lock'));
        expect((await load()).positions[id(week)]!.locked, isFalse);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );
}
