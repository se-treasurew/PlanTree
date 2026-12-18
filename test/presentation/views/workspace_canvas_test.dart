import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent, kSecondaryMouseButton;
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
import 'package:plantree/domain/services/planning_filter_service.dart';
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
          home: WorkspaceTree(mobile: phone),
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

  Finder port(TaskItem item) => key('port-${id(item)}');

  Future<void> holdAtEdge(WidgetTester t, TestGesture drag, Offset edge) async {
    await drag.moveTo(edge);
    await t.pump();
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 32));
    }
  }

  testWidgets(
    'edge pan moves a snapped selection once, skips locks and undoes in one step',
    (t) async {
      await mount(t);
      try {
        final backup = await plans.exportBackup();
        await tap(t, key('layout-free'));
        await tap(t, card(a));
        await tap(t, key('layout-lock'));
        await tap(t, key('tools-grid'));
        await tap(t, find.byTooltip('缩小'));
        await tap(t, key('workspace-multi'));
        for (final item in [a, b, week]) {
          await tap(t, card(item));
        }
        final original = await load();
        final cam = camera(t);
        final before = cam.value.clone();
        final view = t.getRect(key('workspace-canvas'));
        final edge = view.topLeft + const Offset(6, 9);
        final start = t.getCenter(card(b));
        final drag = await t.startGesture(start, kind: PointerDeviceKind.mouse);
        await holdAtEdge(t, drag, edge);
        expect(cam.value.entry(0, 3), greaterThan(before.entry(0, 3) + 60));
        expect(cam.value.entry(1, 3), greaterThan(before.entry(1, 3) + 60));
        expect((await load()).revision, original.revision);
        final motion = controller(t).layout.motion.value!;
        expect(motion.ids, {id(b), id(week)});
        final zoom = cam.value.getMaxScaleOnAxis();
        expect((t.getCenter(card(b)) - edge).distance, lessThan(12 * zoom));
        await drag.up();
        await t.pumpAndSettle();
        final after = await load();
        expect(after.revision, original.revision + 1);
        expect(after.positions[id(a)], original.positions[id(a)]);
        final position = after.positions[id(b)]!;
        expect(position.x % 16, closeTo(0, .001));
        expect(position.y % 16, closeTo(0, .001));
        expect(
          position.x - original.positions[id(b)]!.x,
          closeTo(motion.dx, .001),
        );
        expect(
          after.positions[id(week)]!.x - original.positions[id(week)]!.x,
          closeTo(motion.dx, .001),
        );
        expect((t.getCenter(card(b)) - edge).distance, lessThan(12 * zoom));
        await shortcut(t, LogicalKeyboardKey.keyZ);
        expect((await load()).positions, original.positions);
        await shortcut(t, LogicalKeyboardKey.keyY);
        expect((await load()).positions, after.positions);
        expect(await plans.exportBackup(), backup);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  for (final phone in [false, true]) {
    testWidgets(
      'free edge pan maintains the grab point, pauses and cancels, phone=$phone',
      (t) async {
        await mount(t, phone: phone);
        try {
          await tap(t, key('layout-free'));
          await tap(t, find.byTooltip('适合屏幕'));
          final cam = camera(t);
          final before = await load();
          final view = t.getRect(key('workspace-canvas'));
          final grab = t.getCenter(card(week)) + const Offset(6, 0);
          final edge = view.centerRight - const Offset(6, 0);
          final drag = await t.startGesture(
            grab,
            kind: phone ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
          );
          await t.pump(Duration(milliseconds: phone ? 330 : 16));
          final start = cam.value.clone();
          await holdAtEdge(t, drag, edge);
          expect(cam.value.entry(0, 3), lessThan(start.entry(0, 3) - 60));
          expect(
            (t.getCenter(card(week)) + const Offset(6, 0) - edge).distance,
            lessThan(.1),
          );
          final paused = cam.value.clone();
          await drag.moveTo(view.center);
          await t.pumpAndSettle();
          expect(cam.value, paused);
          expect(
            (t.getCenter(card(week)) + const Offset(6, 0) - view.center)
                .distance,
            lessThan(.1),
          );
          // Selecting the first card opens the phone's bottom selection bar.
          final canvas = t.getRect(key('workspace-canvas'));
          if (phone) {
            expect(canvas.bottom, lessThan(view.bottom));
            await holdAtEdge(t, drag, view.bottomCenter - const Offset(0, 6));
            expect(cam.value, paused);
          }
          await holdAtEdge(t, drag, canvas.bottomCenter - const Offset(0, 6));
          expect(cam.value.entry(1, 3), lessThan(paused.entry(1, 3) - 60));
          final stopped = cam.value.clone();
          if (phone) {
            final second = await t.startGesture(view.center);
            await t.pump();
            await second.up();
          } else {
            await t.sendKeyEvent(LogicalKeyboardKey.escape);
          }
          await t.pumpAndSettle();
          expect(cam.value, stopped);
          expect(controller(t).layout.motion.value, isNull);
          await drag.up();
          await t.pumpAndSettle();
          expect((await load()).revision, before.revision);
          expect(t.takeException(), isNull);
        } finally {
          await close(t);
        }
      },
      variant: phone ? android : windows,
    );
  }

  testWidgets(
    'a locked card, a touch hold without travel and an ordinary swipe do not auto-pan',
    (t) async {
      await mount(t, phone: true);
      try {
        await tap(t, key('layout-free'));
        await tap(t, find.byTooltip('适合屏幕'));
        final cam = camera(t);
        final view = t.getRect(key('workspace-canvas'));
        final edge = view.centerRight - const Offset(7, 0);
        final delta = edge - t.getCenter(card(week));
        cam.value = cam.value.clone()
          ..setEntry(0, 3, cam.value.entry(0, 3) + delta.dx)
          ..setEntry(1, 3, cam.value.entry(1, 3) + delta.dy);
        await t.pumpAndSettle();
        final initial = cam.value.clone();
        final hold = await t.startGesture(edge);
        await t.pump(const Duration(milliseconds: 340));
        await holdAtEdge(t, hold, edge - const Offset(1, 1));
        expect(cam.value, initial);
        expect(controller(t).layout.motion.value?.dx, 0);
        await hold.up();
        await t.pumpAndSettle();
        await controller(t).layout.setLocked({id(week)}, true);
        await t.pumpAndSettle();
        final locked = await load();
        final blocked = await t.startGesture(edge);
        await t.pump(const Duration(milliseconds: 350));
        await holdAtEdge(t, blocked, view.topCenter + const Offset(0, 6));
        expect(controller(t).layout.motion.value, isNull);
        expect(cam.value, initial);
        await blocked.up();
        await t.pumpAndSettle();
        final swipe = await t.startGesture(view.center);
        await swipe.moveBy(const Offset(36, 0));
        await swipe.moveTo(edge);
        await t.pump();
        final panned = cam.value.clone();
        expect(panned, isNot(initial));
        await t.pumpAndSettle();
        expect(cam.value, panned);
        await swipe.up();
        await t.pumpAndSettle();
        expect((await load()).revision, locked.revision);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  Future<TestGesture> wire(
    WidgetTester t,
    TaskItem source,
    Offset target, {
    bool phone = false,
  }) async {
    final start = t.getCenter(port(source));
    final pointer = await t.startGesture(
      start,
      kind: phone ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
    );
    await pointer.moveTo(Offset.lerp(start, target, .5)!);
    await t.pump();
    await pointer.moveTo(target);
    await t.pump();
    expect(key('link-preview'), findsOneWidget);
    expect(key('canvas-tools'), findsNothing);
    return pointer;
  }

  testWidgets(
    'a zoomed wire previews a cross-period parent and leaves locked coordinates intact',
    (t) async {
      final other = await plans.createTask(
        const CreateTaskInput(
          title: '上周实验',
          granularity: Granularity.week,
          periodKey: '2026-W52',
        ),
      );
      await mount(t);
      try {
        expect(port(a), findsNothing);
        await tap(t, key('layout-free'));
        await tap(t, card(a));
        await tap(t, key('layout-lock'));
        await tap(t, find.byTooltip('缩小'));
        await tap(t, find.byTooltip('缩小'));
        final board = await load();
        final backup = await plans.exportBackup();
        final target = t.getCenter(card(other));
        final first = await wire(t, a, target);
        expect(key('link-target'), findsOneWidget);
        expect(find.text('跨期关联 · 上周实验'), findsOneWidget);
        await first.up();
        await t.pumpAndSettle();
        expect(find.text('确认跨期关联'), findsOneWidget);
        await tap(t, find.text('取消').last);
        expect(await plans.exportBackup(), backup);

        final second = await wire(t, a, target);
        await second.up();
        await t.pumpAndSettle();
        await tap(t, find.text('确认改挂'));
        final fresh = await plans.loadCurrent();
        expect(fresh.tasks[a.id]!.parentId, other.id);
        expect(fresh.tasks[a.id]!.periodKey, a.periodKey);
        expect(fresh.tasks[b.id]!.parentId, week.id);
        expect((await load()).revision, board.revision);
        expect((await load()).positions, board.positions);
        await tap(t, find.byTooltip('撤销'));
        expect((await plans.loadCurrent()).tasks[a.id]!.parentId, week.id);
        await tap(t, find.byTooltip('重做'));
        expect((await plans.loadCurrent()).tasks[a.id]!.parentId, other.id);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'wire hit testing tracks wheel zoom and rechecks a renamed target before confirmation',
    (t) async {
      final goal = await plans.saveGoal(title: '读书记录');
      await mount(t);
      try {
        await tap(t, key('layout-free'));
        final target = key('open-goal:${goal.id}');
        final viewport = t.getRect(key('workspace-canvas'));
        final pointer = await wire(t, week, viewport.center);
        final zoom = camera(t).value.getMaxScaleOnAxis();
        await t.sendEventToBinding(
          PointerScrollEvent(
            position: viewport.center,
            kind: PointerDeviceKind.mouse,
            scrollDelta: const Offset(0, 96),
          ),
        );
        await t.pump();
        expect(camera(t).value.getMaxScaleOnAxis(), lessThan(zoom));
        await pointer.moveTo(t.getCenter(target));
        await t.pump();
        expect(find.text('更换上级 · 读书记录'), findsOneWidget);
        await pointer.up();
        await t.pumpAndSettle();
        expect(find.text('确认改挂'), findsOneWidget);
        await plans.saveGoal(previous: goal, title: '新的读书记录');
        await t.pumpAndSettle();
        await tap(t, find.text('确认改挂'));
        expect(find.textContaining('已变化'), findsOneWidget);
        expect((await plans.loadCurrent()).tasks[week.id]!.goalId, isNull);
        expect((await load()).revision, 1);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a wire explains a bad parent, pans at the edge and cancels on Esc or a stale source',
    (t) async {
      await mount(t);
      try {
        await tap(t, key('layout-free'));
        final board = await load();
        final backup = await plans.exportBackup();
        final first = await wire(t, a, t.getCenter(card(b)));
        expect(find.textContaining('粒度更大'), findsOneWidget);
        await first.up();
        await t.pumpAndSettle();
        expect(find.text('确认改挂'), findsNothing);
        expect(find.textContaining('粒度更大'), findsOneWidget);

        final view = t.getRect(key('workspace-canvas'));
        final cam = camera(t);
        final prior = cam.value.clone();
        final second = await wire(t, a, view.centerRight - const Offset(4, 0));
        await t.pump(const Duration(milliseconds: 32));
        await t.pump(const Duration(milliseconds: 32));
        expect(cam.value.storage[12], lessThan(prior.storage[12]));
        await second.moveTo(t.getCenter(key('open-independent')));
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await second.up();
        await t.pumpAndSettle();
        expect(key('link-preview'), findsNothing);
        expect(find.text('确认改挂'), findsNothing);
        expect(await plans.exportBackup(), backup);

        final stale = await wire(t, a, t.getCenter(key('open-independent')));
        await plans.deleteTask(a);
        await t.pump(const Duration(milliseconds: 100));
        await t.pump();
        await stale.up();
        await t.pumpAndSettle();
        expect(port(a), findsNothing);
        expect(find.text('确认改挂'), findsNothing);
        expect((await load()).revision, board.revision);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a touch wire can be cancelled with a second finger or detached at the independent group',
    (t) async {
      await mount(t, phone: true);
      try {
        await tap(t, key('layout-free'));
        final before = await load();
        final target = t.getCenter(key('open-independent'));
        final first = await wire(t, a, target, phone: true);
        final second = await t.startGesture(t.getCenter(card(b)));
        await t.pump();
        await second.up();
        await first.up();
        await t.pumpAndSettle();
        expect(key('link-preview'), findsNothing);
        expect(key('inspector-lock'), findsNothing);
        expect(find.text('确认改挂'), findsNothing);

        final active = await wire(t, a, target, phone: true);
        await active.up();
        await t.pumpAndSettle();
        await tap(t, find.text('确认改挂'));
        expect(
          (await plans.loadCurrent()).tasks[a.id]!.parent.isIndependent,
          isTrue,
        );
        expect((await load()).revision, before.revision);
        expect(controller(t).byTime, isFalse);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'both perspectives let a phone search for a distant parent without precision dragging',
    (t) async {
      final goal = await plans.saveGoal(title: '远处目标');
      await mount(t, phone: true);
      try {
        await tap(t, key('layout-free'));
        await tap(t, port(a));
        expect(key('planning-parent-search'), findsOneWidget);
        await tap(t, find.byTooltip('取消选择'));
        await tap(t, key('workspace-tab-time'));
        await tap(t, key('layout-free'));
        expect(port(a), findsNothing);
        await tap(t, find.byTooltip('适合屏幕'));
        await tap(t, card(a));
        await tap(t, find.byTooltip('收起详情'));
        await tap(t, key('tools-toggle'));
        await tap(t, key('tools-parent'));
        await t.enterText(key('planning-parent-search'), '远处');
        await t.pumpAndSettle();
        await tap(
          t,
          find.descendant(of: find.byType(Dialog), matching: find.text('远处目标')),
        );
        expect(find.text('改挂预览'), findsOneWidget);
        await tap(t, find.text('确认改挂'));
        final updated = (await plans.loadCurrent()).tasks[a.id]!;
        expect(updated.goalId, goal.id);
        expect(updated.periodKey, a.periodKey);
        expect(controller(t).byTime, isTrue);
        expect(port(a), findsNothing);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'grid snaps the grabbed corner in world units and keeps the rest of the selection together',
    (t) async {
      await mount(t);
      try {
        final backup = await plans.exportBackup();
        await tap(t, key('layout-free'));
        expect(key('canvas-grid'), findsNothing);
        final original = await load();
        await tap(t, key('tools-grid'));
        expect(key('canvas-grid'), findsOneWidget);
        expect((await load()).revision, original.revision);
        await tap(t, key('workspace-multi'));
        await tap(t, card(week));
        await tap(t, card(a));
        expect(port(a), findsNothing);
        await tap(t, find.byTooltip('缩小'));
        await drag(t, card(a), const Offset(-460, -121));
        final moved = await load();
        final anchor = moved.positions[id(a)]!;
        expect(anchor.x, lessThan(0));
        expect(anchor.x % 16, closeTo(0, .0001));
        expect(anchor.y % 16, closeTo(0, .0001));
        final parent = moved.positions[id(week)]!;
        final start = original.positions[id(a)]!;
        final root = original.positions[id(week)]!;
        expect(parent.x - anchor.x, closeTo(root.x - start.x, .0001));
        expect(parent.y - anchor.y, closeTo(root.y - start.y, .0001));
        expect(moved.positions[id(b)], original.positions[id(b)]);
        await tap(t, find.byTooltip('撤销移动节点'));
        expect((await load()).positions, original.positions);
        await tap(t, key('tools-grid'));
        expect(key('canvas-grid'), findsNothing);
        expect(await plans.exportBackup(), backup);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'the movable palette aligns selection against a locked edge as one reversible action',
    (t) async {
      await mount(t);
      try {
        await tap(t, key('layout-free'));
        final backup = await plans.exportBackup();
        final start = t.getCenter(key('canvas-tools'));
        await t.drag(key('tools-toggle'), const Offset(-140, 30));
        await t.pumpAndSettle();
        expect(t.getCenter(key('canvas-tools')).dx, lessThan(start.dx - 75));
        await tap(t, key('tools-toggle'));
        expect(key('tools-align'), findsNothing);
        await tap(t, key('tools-toggle'));
        await drag(t, card(b), const Offset(95, 16));
        await tap(t, key('layout-lock'));
        await tap(t, key('workspace-multi'));
        await tap(t, card(a));
        await tap(t, card(b));
        final before = await load();
        await tap(t, key('tools-align'));
        await tap(t, find.text('右对齐'));
        final aligned = await load();
        expect(aligned.revision, before.revision + 1);
        expect(aligned.positions[id(a)]!.x, before.positions[id(b)]!.x);
        expect(aligned.positions[id(a)]!.y, before.positions[id(a)]!.y);
        expect(aligned.positions[id(b)], before.positions[id(b)]);
        expect(find.byTooltip('撤销对齐卡片'), findsOneWidget);
        await shortcut(t, LogicalKeyboardKey.keyZ);
        expect((await load()).positions, before.positions);
        await tap(t, find.byTooltip('重做对齐卡片'));
        expect((await load()).positions, aligned.positions);
        await tap(t, key('tools-align'));
        await tap(t, find.text('底对齐'));
        expect(find.text('对齐后卡片会重叠'), findsOneWidget);
        await tap(t, find.text('取消').last);
        expect((await load()).positions, aligned.positions);
        expect(await plans.exportBackup(), backup);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'phone time tools stay reachable after rotation and align week and day without editing tasks',
    (t) async {
      await mount(t, phone: true);
      try {
        final backup = await plans.exportBackup();
        await tap(t, key('workspace-tab-time'));
        await tap(t, key('layout-free'));
        await tap(t, key('tools-toggle'));
        await tap(t, key('tools-grid'));
        expect(key('canvas-grid'), findsOneWidget);
        await t.drag(key('tools-toggle'), const Offset(-40, 125));
        await t.pumpAndSettle();
        t.view.physicalSize = const Size(740, 360);
        await t.pumpAndSettle();
        expect(key('tools-grid').hitTestable(), findsOneWidget);
        expect(key('tools-align').hitTestable(), findsOneWidget);
        await tap(t, key('workspace-multi'));
        final c = controller(t);
        final before = (await load('time:2026-12'));
        c.editor.box([id(week), id(a)]);
        await t.pumpAndSettle();
        expect(c.editor.taskIds, {week.id, a.id});
        await tap(t, key('tools-align'));
        await tap(t, find.text('左对齐'));
        if (find.text('仍然对齐').evaluate().isNotEmpty) {
          await tap(t, find.text('仍然对齐'));
        }
        final after = await load('time:2026-12');
        expect(after.revision, before.revision + 1);
        expect(after.positions[id(week)]!.x, after.positions[id(a)]!.x);
        expect(await plans.exportBackup(), backup);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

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
    'a historical card and linked tasks can move without changing history',
    (t) async {
      final tasks = LocalTaskRepository(db, clockUtc: () => today.toUtc());
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2027-01-01');
      final record = (await plans.loadHistory(a.id)).history.single;
      final oldId = 'record:${record.id}';
      final before = await plans.exportBackup();
      await mount(t);
      try {
        await tap(t, key('workspace-tab-time'));
        await tap(t, find.byTooltip('显示历史安排'));
        await tap(t, key('layout-free'));
        await tap(t, key('open-$oldId'));
        expect(find.text('历史安排 · 只读'), findsOneWidget);
        await tap(t, key('workspace-multi'));
        await tap(t, key('open-$oldId'));
        await tap(t, card(b));
        await tap(t, card(week));
        expect(controller(t).editor.nodeIds, {oldId, id(b), id(week)});
        expect(controller(t).editor.layoutOnly, isTrue);
        expect(find.byTooltip('批量改期'), findsNothing);
        final original = await load('time:2026-12');
        await drag(t, card(b), const Offset(-56, -82));
        final changed = await load('time:2026-12');
        for (final node in [oldId, id(b), id(week)]) {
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
        expect(port(a).hitTestable(), findsOneWidget);
        expect(port(b).hitTestable(), findsNothing);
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
    'rapid paging, list and goal retain the intended month and zoom',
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
        await tap(t, key('workspace-tab-goal'));
        expect(c.byTime, isFalse);
        await tap(t, key('workspace-tab-time'));
        expect(camera(t).value, dec);
        await tap(t, find.byTooltip('下个月'));
        expect(camera(t).value, jan);
        expect((await load('time:2027-02')).revision, 0);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  for (final phone in [false, true]) {
    testWidgets(
      'folding a whole projection keeps the two perspectives and filters independent, phone=$phone',
      (t) async {
        await mount(t, phone: phone);
        final c = controller(t);
        Future<void> choose(String action) async {
          if (phone) await tap(t, key('workspace-branches'));
          await tap(t, find.text(action));
        }

        try {
          expect(c.canExpandAll, isFalse);
          c.select(c.projection[id(a)]!);
          await t.pumpAndSettle();
          await choose('全部折叠');
          expect(c.folded, {'independent', id(week)});
          expect(c.selected?.nodeId, 'independent');
          expect(c.canCollapseAll, isFalse);
          expect(card(week), findsNothing);
          await tap(t, key('fold-independent'));
          expect(card(week), findsOneWidget);
          expect(card(a), findsNothing);
          expect(c.canExpandAll && c.canCollapseAll, isTrue);

          await tap(t, key('workspace-tab-time'));
          expect(card(a), findsOneWidget);
          await choose('全部折叠');
          expect(c.folded, {id(week)});
          expect(card(a), findsNothing);
          c.setFilter(PlanningFilter.todo);
          await t.pumpAndSettle();
          expect(card(a), findsOneWidget);
          await choose('全部折叠');
          await tap(t, key('workspace-tab-goal'));
          expect(card(a), findsOneWidget);
          await tap(t, key('workspace-tab-time'));
          expect(card(a), findsNothing);
          await choose('全部展开');
          expect(card(a), findsOneWidget);
          c.setFilter(PlanningFilter.all);
          await t.pumpAndSettle();
          expect(card(a), findsNothing);
          await choose('全部展开');

          await tap(t, key('workspace-tab-goal'));
          expect(c.folded, {id(week)});
          await tap(t, find.byTooltip('切换到列表'));
          await choose('全部展开');
          expect(card(a), findsOneWidget);
          await choose('全部折叠');
          expect(card(week), findsNothing);
          expect(t.takeException(), isNull);
        } finally {
          await close(t);
        }
      },
      variant: phone ? android : windows,
    );
  }

  testWidgets(
    'collapse all frames independent roots on a short landscape phone',
    (t) async {
      final previous = await plans.createTask(
        const CreateTaskInput(
          title: '上周实验',
          granularity: Granularity.week,
          periodKey: '2026-W52',
        ),
      );
      final independent = await plans.createTask(
        const CreateTaskInput(
          title: '取快递',
          granularity: Granularity.day,
          periodKey: '2026-12-31',
        ),
      );
      await mount(t, phone: true);
      try {
        await tap(t, key('workspace-tab-time'));
        t.view.physicalSize = const Size(740, 336);
        await t.pumpAndSettle();
        await tap(t, key('workspace-branches'));
        await tap(t, find.text('全部折叠'));
        final visible = t.getRect(key('workspace-canvas'));
        for (final root in [week, previous, independent]) {
          final bounds = t.getRect(card(root));
          expect(visible.contains(bounds.topLeft), isTrue, reason: root.title);
          expect(
            visible.contains(bounds.bottomRight),
            isTrue,
            reason: root.title,
          );
        }
        expect(card(a), findsNothing);
        await tap(t, find.byTooltip('放大'));
        final zoomed = camera(t).value.clone();
        await tap(t, key('workspace-tab-goal'));
        await tap(t, key('workspace-tab-time'));
        expect(camera(t).value, zoomed);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'time graph folds a historical selection to its parent and ignores list-only groups',
    (t) async {
      final tasks = LocalTaskRepository(db, clockUtc: () => today.toUtc());
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2027-01-01');
      final visit = (await plans.loadHistory(a.id)).history.single;
      final history = key('open-record:${visit.id}');
      await mount(t);
      try {
        final c = controller(t);
        await tap(t, key('workspace-tab-time'));
        await tap(t, find.byTooltip('显示历史安排'));
        await tap(t, history);
        expect(c.selected?.record?.id, visit.id);
        await tap(t, find.text('全部折叠'));
        expect(c.selected?.taskId, week.id);
        expect(history, findsNothing);
        await tap(t, find.byTooltip('切换到列表'));
        expect(c.canExpandAll, isFalse);
        await tap(t, find.text('全部折叠'));
        await tap(t, find.text('全部展开'));
        expect(history, findsOneWidget);
        await tap(t, find.byTooltip('切换到树形图'));
        expect(history, findsNothing);
        expect(c.canExpandAll, isTrue);
        await tap(t, find.text('全部展开'));
        await tap(t, history);
        await tap(t, key('time-visit'));
        expect(c.monthKey, '2027-01');
        expect(c.selected?.taskId, a.id);
        expect(c.selected?.record, isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'folding removes hidden picks without editing tasks, locked positions or undo',
    (t) async {
      await mount(t);
      try {
        final c = controller(t);
        await tap(t, key('layout-free'));
        await tap(t, card(a));
        await tap(t, key('layout-lock'));
        final board = await load();
        final backup = await plans.exportBackup();
        await tap(t, key('workspace-multi'));
        await tap(t, card(b));
        await tap(t, card(week));
        expect(c.editor.count, 2);
        await tap(t, find.text('全部折叠'));
        expect(c.editor.nodeIds, isEmpty);
        expect(c.selected?.nodeId, 'independent');
        expect(c.layout.canReverse, isTrue);
        await tap(t, find.text('全部展开'));
        expect(c.editor.nodeIds, isEmpty);
        expect(c.layout.locked(id(a)), isTrue);
        expect(card(a), findsOneWidget);
        expect((await load()).revision, board.revision);
        expect((await load()).positions, board.positions);
        expect(await plans.exportBackup(), backup);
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
        expect(find.text('3 项任务\n长按移动 · 拖线改挂'), findsOneWidget);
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
