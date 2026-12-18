import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/canvas_layer.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/planning_repository.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/planning_filter_service.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/views/planning_preview/preview_controller.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_map.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_map_geometry.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_tree.dart';

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  final date = DateTime(2026, 12, 17, 10);
  late AppDatabase db;
  late LocalPlanningRepository plans;
  late LocalTaskRepository tasks;
  late TaskItem week, a, b, independent;

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    plans = LocalPlanningRepository(db, clock: () => date);
    tasks = LocalTaskRepository(db, clockUtc: () => date.toUtc());
    final goal = await plans.saveGoal(title: '研究方向', note: '设计对照组');
    week = await plans.createTask(
      CreateTaskInput(
        title: '实验',
        goalId: goal.id,
        granularity: Granularity.week,
        periodKey: '2026-W51',
      ),
    );
    a = await plans.createTask(
      CreateTaskInput(
        title: '跨周样本',
        parentId: week.id,
        granularity: Granularity.day,
        periodKey: '2026-12-13',
        note: '查阅原始记录',
        color: TaskColor.purple,
      ),
    );
    b = await plans.createTask(
      CreateTaskInput(
        title: '实验图',
        parentId: week.id,
        granularity: Granularity.day,
        periodKey: '2026-12-17',
      ),
    );
    independent = await plans.createTask(
      const CreateTaskInput(
        title: '临时事项',
        granularity: Granularity.week,
        periodKey: '2026-W52',
      ),
    );
  });

  Finder key(String id) => find.byKey(ValueKey(id));
  String id(TaskItem task) => 'task:${task.id}';
  Finder card(TaskItem task) => key('open-${id(task)}');
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  Future<WorkspaceTreeController> mount(
    WidgetTester t, {
    bool mobile = false,
    ValueNotifier<bool>? visible,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = mobile ? const Size(390, 800) : const Size(1400, 880);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoryProvider.overrideWithValue(plans),
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(
            LocalSettingsRepository(db),
          ),
          localClockProvider.overrideWithValue(() => date),
        ],
        child: MaterialApp(
          theme: AppTheme.crispLight().copyWith(
            platform: mobile ? TargetPlatform.android : TargetPlatform.windows,
          ),
          home: ValueListenableBuilder(
            valueListenable: visible ?? const AlwaysStoppedAnimation(true),
            builder: (_, show, child) =>
                show ? child! : const SizedBox.shrink(),
            child: WorkspaceTree(
              classic: const SizedBox.shrink(),
              mobile: mobile,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return t
        .widget<PreviewWorkspace>(find.byType(PreviewWorkspace))
        .workspaceController!;
  }

  WorkspaceMap map(WidgetTester t) =>
      t.widget<WorkspaceMap>(find.byType(WorkspaceMap));

  Future<void> zoom(WidgetTester t, TaskItem task, double scale) async {
    final m = map(t);
    final n = m.layout.nodes.firstWhere(
      (n) => n.node.taskId == task.id && n.node.task != null,
    );
    m.camera.value = WorkspaceMapGeometry.centerOn(
      Offset(n.x + n.width / 2, n.y + n.height / 2),
      scale,
      t.getSize(key('workspace-canvas')),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'time columns filter references without changing the goal graph',
    (t) async {
      final annual = await plans.createTask(
        const CreateTaskInput(
          title: '年度课题',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      final prev = await plans.createTask(
        CreateTaskInput(
          title: '上月项目',
          granularity: Granularity.month,
          periodKey: '2026-11',
          parentId: annual.id,
        ),
      );
      final direct = await plans.createTask(
        CreateTaskInput(
          title: '直连任务',
          granularity: Granularity.day,
          periodKey: '2026-12-23',
          parentId: prev.id,
        ),
      );
      final c = await mount(t);
      try {
        final backup = await plans.exportBackup();
        final goalPaths = c.projection.ancestors(id(direct)).toList();
        final goalLayout = map(t).layout.nodes
            .map((n) => (n.node.nodeId, n.x, n.y))
            .toList();
        await tap(t, key('workspace-tab-time'));
        expect(c.references, 2);
        expect(c.matches, {week.id, a.id, b.id, independent.id, direct.id});
        expect(c.projection.ancestors(id(direct)), [id(prev), id(annual)]);
        expect(
          c.projection.nodes.where((n) => n.nodeId.startsWith('period:')),
          isEmpty,
        );
        expect(c.editor.accepts(c.projection[id(prev)]!), isFalse);
        for (final col in ['年', '月', '周', '日']) {
          expect(find.text('$col任务'), findsOneWidget);
        }
        double x(TaskItem task) =>
            map(t).layout.nodes.singleWhere((n) => n.node.taskId == task.id).x;
        expect(x(annual), lessThan(x(prev)));
        expect(x(prev), lessThan(x(week)));
        expect(x(week), lessThan(x(direct)));
        expect(x(b), x(direct));
        final heading = t.getCenter(key('time-heading-day')).dx;
        final node = t.getCenter(find.byKey(ValueKey(id(direct)))).dx;
        expect(heading, closeTo(node, 1));
        await tap(t, key('time-keep-parents'));
        expect(c.projection[id(prev)], isNull);
        expect(c.projection[id(direct)]!.task!.parentId, prev.id);
        expect(c.projection.ancestors(id(direct)), isEmpty);
        expect(x(b), x(direct));
        await tap(t, key('time-only-month'));
        expect(c.onlyMonth, isFalse);
        expect(c.matches, hasLength(7));
        expect(c.projection.ancestors(id(direct)), [id(prev), id(annual)]);
        await tap(t, find.byTooltip('下个月'));
        expect(c.onlyMonth, isTrue);
        expect(c.projection.roots, isEmpty);
        await tap(t, find.text('该月暂无安排 · 查看全部任务'));
        expect(c.matches, hasLength(7));
        await tap(t, key('workspace-tab-goal'));
        expect(c.projection.ancestors(id(direct)), goalPaths);
        expect(
          map(t).layout.nodes.map((n) => (n.node.nodeId, n.x, n.y)).toList(),
          goalLayout,
        );
        expect(await plans.exportBackup(), backup);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'time scope, quick history and cross-year return use the same identity',
    (t) async {
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2027-01-02');
      final history = (await plans.loadHistory(a.id)).history.single;
      final c = await mount(t);
      try {
        final backup = await plans.exportBackup();
        await tap(t, key('workspace-tab-time'));
        expect(c.showHistory, isFalse);
        expect(c.projection[id(a)], isNull);
        await tap(t, card(b));
        expect(c.selected?.taskId, b.id);
        expect(key('time-visit'), findsNothing);
        await tap(t, find.byTooltip('显示历史安排'));
        expect(c.closedArrangements, 1);
        expect(c.matches, isNot(contains(a.id)));
        await tap(t, key('open-record:${history.id}'));
        await tap(t, key('time-visit'));
        expect(c.monthKey, '2027-01');
        expect(c.selected?.taskId, a.id);
        expect(c.closedArrangements, 0);
        await tap(t, key('time-visit'));
        expect(c.selected?.record?.id, history.id);
        expect(c.monthKey, '2026-12');
        await tap(t, key('time-only-month'));
        expect(c.closedArrangements, 1);
        expect(c.projection[id(a)]?.task?.periodKey, '2027-01-02');
        expect(c.projection['record:${history.id}']?.period, history.origin);
        await tap(t, find.byTooltip('隐藏历史安排'));
        expect(c.closedArrangements, 0);
        expect(c.selected?.nodeId, id(a));
        expect(c.onlyMonth, isFalse);
        expect(await plans.exportBackup(), backup);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a saved time board keeps coordinates, locks and old bucket positions',
    (t) async {
      final old = await plans.layouts.load('time:2026-12');
      final saved = await plans.layouts.save(
        old,
        free: true,
        updates: {
          id(a): (x: -82.0, y: 47.0, locked: true),
          id(week): (x: 260.0, y: 91.0, locked: false),
          'period:2026-W51': (x: 100.0, y: 160.0, locked: true),
        },
      );
      final c = await mount(t);
      try {
        await tap(t, key('workspace-tab-time'));
        expect(c.layout.active, isTrue);
        expect(find.text('年任务'), findsNothing);
        expect(c.layout.locked(id(a)), isTrue);
        expect(c.projection['period:2026-W51'], isNull);
        await tap(t, key('layout-auto'));
        expect(find.text('年任务'), findsOneWidget);
        await tap(t, key('layout-free'));
        final positions = (await plans.layouts.load(old.key)).positions;
        for (final key in saved.positions.keys) {
          expect(positions[key], saved.positions[key]);
        }
        expect(find.text('年任务'), findsNothing);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'narrow time controls stay usable after rotation and entering a sparse month',
    (t) async {
      final c = await mount(t, mobile: true);
      try {
        t.view.physicalSize = const Size(320, 568);
        await t.pumpAndSettle();
        await tap(t, key('workspace-tab-time'));
        expect(find.text('仅看该月'), findsOneWidget);
        expect(find.text('12/17'), findsOneWidget);
        final bottom = t.getBottomLeft(key('workspace-canvas')).dy;
        expect(
          t.getTopLeft(key('map-toggle')).dy,
          greaterThanOrEqualTo(bottom),
        );
        expect(
          t.getTopLeft(key('canvas-layers')).dy,
          greaterThanOrEqualTo(bottom),
        );
        expect(key('layout-auto').hitTestable(), findsOneWidget);
        expect(key('layout-free').hitTestable(), findsOneWidget);
        final fit = find.byTooltip('适合屏幕');
        final before = t.getRect(fit);
        expect(before.height, greaterThanOrEqualTo(44));
        await tap(t, key('map-toggle'));
        expect(key('map-surface').hitTestable(), findsOneWidget);
        expect(t.getRect(fit), before);
        await tap(t, key('map-toggle'));
        expect(
          t.getSize(card(b)).height * map(t).camera.value.getMaxScaleOnAxis(),
          greaterThan(40),
        );
        await tap(t, key('time-scope'));
        await tap(t, key('time-only-month'));
        expect(c.onlyMonth, isFalse);
        await tap(t, find.text('完成'));
        expect(find.text('全部月份'), findsOneWidget);
        t.view.physicalSize = const Size(740, 360);
        await t.pumpAndSettle();
        expect(key('time-scope').hitTestable(), findsOneWidget);
        await tap(t, key('time-scope'));
        await tap(t, key('time-only-month'));
        await tap(t, key('time-keep-parents'));
        await tap(t, find.text('完成'));
        expect(c.keepParents, isFalse);
        expect(c.onlyMonth, isTrue);
        await tap(t, key('workspace-tab-goal'));
        expect(key('time-scope'), findsNothing);
        await tap(t, key('workspace-tab-time'));
        expect(c.keepParents, isFalse);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'month cameras remember manual zoom but reframe after phone rotation',
    (t) async {
      for (final period in ['2026-12', '2027-01']) {
        await plans.createTask(
          CreateTaskInput(
            title: '月计划 $period',
            granularity: Granularity.month,
            periodKey: period,
          ),
        );
      }
      await mount(t, mobile: true);
      try {
        t.view.physicalSize = const Size(740, 360);
        await t.pumpAndSettle();
        await tap(t, key('workspace-tab-time'));
        await tap(t, find.byTooltip('放大'));
        final zoomed = map(t).camera.value.clone();
        await tap(t, find.byTooltip('下个月'));
        await tap(t, find.byTooltip('上个月'));
        expect(map(t).camera.value, zoomed);
        await tap(t, find.byTooltip('下个月'));
        t.view.physicalSize = const Size(390, 800);
        await t.pumpAndSettle();
        await tap(t, find.byTooltip('上个月'));
        for (final level in Granularity.values) {
          expect(key('time-heading-${level.name}'), findsOneWidget);
        }
        expect(card(a).hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  test(
    'map preserves aspect ratio and inverts negative pans below 100 percent',
    () {
      const view = Size(300, 150);
      const scene = Size(2000, 500);
      final geometry = WorkspaceMapGeometry(scene, const Size(200, 120));
      expect(geometry.content, const Rect.fromLTWH(0, 35, 200, 50));
      expect(geometry.toScene(const Offset(-5, 180)), const Offset(0, 500));
      const center = Offset(1360, 260);
      final matrix = WorkspaceMapGeometry.centerOn(center, .5, view);
      expect(matrix.getMaxScaleOnAxis(), .5);
      expect(geometry.toScene(geometry.toMap(center)), center);
      expect(
        geometry.visibleRect(matrix, view),
        Rect.fromCenter(center: geometry.toMap(center), width: 60, height: 30),
      );
      expect(WorkspaceMapGeometry.overflows(matrix, scene, view), isTrue);
      expect(
        WorkspaceMapGeometry.overflows(
          WorkspaceMapGeometry.centerOn(scene.center(Offset.zero), .15, view),
          scene,
          view,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'desktop map opens only on overflow, jumps and drags without changing zoom or selection',
    (t) async {
      final c = await mount(t);
      try {
        expect(key('map-surface'), findsNothing);
        c.select(c.projection[id(a)]!);
        await t.pumpAndSettle();
        await zoom(t, a, 2);
        final surface = key('map-surface');
        expect(surface, findsOneWidget);
        final cam = map(t).camera;
        final before = cam.value.clone();
        await tap(t, surface);
        expect(cam.value, isNot(before));
        final jumped = cam.value.clone();
        await t.drag(
          surface,
          const Offset(35, 0),
          kind: PointerDeviceKind.mouse,
        );
        await t.pumpAndSettle();
        expect(cam.value.entry(0, 3), lessThan(jumped.entry(0, 3)));
        expect(cam.value.getMaxScaleOnAxis(), 2);
        expect(c.selected!.taskId, a.id);
        await tap(t, key('map-toggle'));
        expect(surface, findsNothing);
        await tap(t, key('map-auto'));
        expect(surface, findsOneWidget);
        await tap(t, find.byTooltip('适合屏幕'));
        expect(surface, findsNothing);
        expect((await plans.layouts.load('goal')).revision, 0);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'phone map stays manual on either diagram and survives layout changes and rotation',
    (t) async {
      final c = await mount(t, mobile: true);
      try {
        await zoom(t, a, 1.9);
        expect(key('map-surface'), findsNothing);
        await tap(t, key('map-toggle'));
        expect(key('map-surface'), findsOneWidget);
        await tap(t, key('layout-free'));
        expect(key('map-surface'), findsOneWidget);
        final revision = c.layout.board!.revision;
        final before = map(t).camera.value.clone();
        await t.drag(key('map-surface'), const Offset(30, -28));
        await t.pumpAndSettle();
        expect(map(t).camera.value, isNot(before));
        expect(c.layout.board!.revision, revision);
        await tap(t, key('workspace-tab-time'));
        expect(key('map-surface'), findsNothing);
        await tap(t, key('layout-free'));
        await tap(t, key('map-toggle'));
        t.view.physicalSize = const Size(740, 360);
        await t.pumpAndSettle();
        expect(key('map-surface'), findsOneWidget);
        expect(t.takeException(), isNull);
        await tap(t, key('map-toggle'));
        await tap(t, key('workspace-tab-goal'));
        expect(key('map-surface'), findsOneWidget);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );
  testWidgets(
    'task layers keep required paths, support search and never change layouts or task history',
    (t) async {
      await plans.changeStatus(week, TaskStatus.done);
      await plans.changeStatus(b, TaskStatus.cancelled);
      final c = await mount(t);
      try {
        await tap(t, key('layout-free'));
        final saved = await plans.layouts.load('goal');
        final backup = await plans.exportBackup();
        await tap(t, key('canvas-layers'));
        for (final name in ['completed', 'cancelled', 'independent']) {
          await tap(t, key('layer-$name'));
        }
        await tap(t, find.byTooltip('关闭图层'));
        expect(c.matches, {a.id});
        expect(c.layers.contextOnly(c.projection[id(week)]!), isTrue);
        expect(card(a), findsOneWidget);
        expect(card(b), findsNothing);
        expect(card(independent), findsNothing);
        c.editor.reveal(id(independent));
        await t.pumpAndSettle();
        expect(c.temporarilyShown, isTrue);
        expect(c.selected!.taskId, independent.id);
        expect(c.matches, {a.id});
        await tap(t, find.text('临时显示中 · 恢复图层'));
        expect(c.selectionHidden, isTrue);
        expect(card(independent), findsNothing);
        await tap(t, find.byTooltip('切换到列表'));
        expect(card(b), findsOneWidget);
        await tap(t, find.byTooltip('切换到树形图'));
        expect(card(b), findsNothing);
        await tap(t, key('canvas-layers'));
        await tap(t, key('layers-reset'));
        await tap(t, find.byTooltip('关闭图层'));
        expect(c.matches, hasLength(4));
        expect(c.layers.customized, isFalse);
        final after = await plans.layouts.load('goal');
        expect(after.revision, saved.revision);
        expect(after.positions, saved.positions);
        expect(await plans.exportBackup(), backup);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'goal and time layers stay separate and hiding links preserves attribution',
    (t) async {
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2026-12-28');
      final record = (await plans.loadHistory(a.id)).history.single;
      final recordId = 'record:${record.id}';
      final c = await mount(t);
      try {
        bool linked(String child) =>
            map(t).layout.edges.any((edge) => edge.toTaskId == child);
        expect(linked(id(a)), isTrue);
        expect(c.layers.crossPeriod(c.projection[id(a)]!), isTrue);
        c.layers.toggle(CanvasLayer.crossPeriod);
        await t.pumpAndSettle();
        expect(linked(id(a)), isFalse);
        expect(linked(id(b)), isTrue);
        expect(c.projection.ancestors(id(a)).first, id(week));
        await tap(t, key('workspace-tab-time'));
        expect(c.layers.customized, isFalse);
        expect(linked(recordId), isFalse);
        await tap(t, find.byTooltip('显示历史安排'));
        expect(linked(recordId), isTrue);
        c.layers.toggle(CanvasLayer.crossPeriod);
        c.layers.toggle(CanvasLayer.historyLinks);
        await t.pumpAndSettle();
        expect(c.projection[recordId]!.record!.id, record.id);
        expect(linked(recordId), isFalse);
        expect(linked(id(a)), isFalse);
        expect(c.projection.ancestors(id(a)), [id(week)]);
        c.layers.toggle(CanvasLayer.history);
        await t.pumpAndSettle();
        expect(c.projection[recordId], isNull);
        expect(c.showHistory, isFalse);
        await tap(t, find.byTooltip('显示历史安排'));
        expect(c.projection[recordId], isNotNull);
        c.setFilter(PlanningFilter.todo);
        await t.pumpAndSettle();
        expect(c.projection[recordId], isNull);
        c.setFilter(PlanningFilter.all);
        c.layers.reset();
        await t.pumpAndSettle();
        expect(linked(id(a)), isTrue);
        expect(c.showHistory, isFalse);
        await tap(t, find.byTooltip('显示历史安排'));
        expect(linked(recordId), isTrue);
        await tap(t, key('workspace-tab-goal'));
        expect(c.layers.shows(CanvasLayer.crossPeriod), isFalse);
        c.layers.toggle(CanvasLayer.links);
        await t.pumpAndSettle();
        expect(map(t).layout.edges, isEmpty);
        expect(c.projection[id(a)]!.task!.parentId, week.id);
        expect(c.projection[id(a)]!.task!.periodKey, '2026-12-28');
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets('reset remains reachable when all independent cards are hidden', (
    t,
  ) async {
    final goal = (await plans.loadCurrent()).goals.values.single;
    await plans.deleteTask(a);
    await plans.deleteTask(b);
    await plans.deleteTask(week);
    await plans.changeGoal(goal, GoalAction.delete);
    final c = await mount(t, mobile: true);
    try {
      await tap(t, key('canvas-layers'));
      await tap(t, key('layer-independent'));
      await tap(t, find.byTooltip('关闭图层'));
      expect(c.projection.nodes, isEmpty);
      await tap(t, find.text('当前没有可见任务 · 恢复图层'));
      expect(card(independent), findsOneWidget);
    } finally {
      await close(t);
    }
  }, variant: android);

  testWidgets(
    'time layers follow month changes but never leak into a different workspace',
    (t) async {
      final c = await mount(t);
      try {
        await tap(t, key('layout-free'));
        c.editor.toggle();
        c.editor.box([id(a), id(independent)]);
        expect(c.editor.count, 2);
        c.layers.toggle(CanvasLayer.independent);
        await t.pumpAndSettle();
        expect(c.editor.nodeIds, {id(a)});
        c.editor.toggle();
        await t.pumpAndSettle();
        await tap(t, key('workspace-tab-time'));
        c.layers.toggle(CanvasLayer.colors);
        c.goToMonth(DateTime(2027, 1));
        await t.pumpAndSettle();
        expect(c.layers.shows(CanvasLayer.colors), isFalse);
        expect(c.layers.shows(CanvasLayer.independent), isTrue);
        await close(t);
        final fresh = await mount(t);
        expect(fresh.layers.customized, isFalse);
        await tap(t, key('workspace-tab-time'));
        expect(fresh.layers.customized, isFalse);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'leaving the tree keeps layer choices and an explicit calendar jump reveals a hidden task',
    (t) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      final c = await mount(t, visible: visible);
      try {
        c.layers.toggle(CanvasLayer.independent);
        await t.pumpAndSettle();
        await tap(t, key('workspace-tab-time'));
        c.layers.toggle(CanvasLayer.history);
        c.layers.toggle(CanvasLayer.notes);
        await t.pumpAndSettle();
        visible.value = false;
        await t.pumpAndSettle();
        expect(find.byType(WorkspaceTree), findsNothing);
        visible.value = true;
        await t.pumpAndSettle();
        final next = map(t).controller;
        expect(next, isNot(same(c)));
        expect(next.layers.shows(CanvasLayer.independent), isFalse);
        expect(next.layers.shows(CanvasLayer.notes), isTrue);
        await tap(t, key('workspace-tab-time'));
        expect(next.showHistory, isTrue);
        expect(next.layers.shows(CanvasLayer.notes), isFalse);
        expect(next.layers.shows(CanvasLayer.independent), isTrue);
        final container = ProviderScope.containerOf(
          t.element(find.byType(WorkspaceTree)),
          listen: false,
        );
        container
            .read(planningNavigationProvider.notifier)
            .locate(independent.id);
        await t.pumpAndSettle();
        final located = map(t).controller;
        expect(located.temporarilyShown, isTrue);
        expect(located.selected!.taskId, independent.id);
        expect(located.layers.shows(CanvasLayer.independent), isFalse);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a calendar history link reveals only the requested hidden visit, then restores layers',
    (t) async {
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2026-12-17');
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2026-12-21');
      final history = (await plans.loadHistory(a.id)).history;
      final latest = (await plans.loadCurrent()).tasks[a.id]!;
      await plans.changeStatus(latest, TaskStatus.done);
      final c = await mount(t);
      try {
        await tap(t, key('workspace-tab-time'));
        c.layers.toggle(CanvasLayer.completed);
        await t.pumpAndSettle();
        expect(c.projection[id(a)], isNull);
        expect(history, hasLength(2));
        await tap(t, key('workspace-tab-goal'));
        c.locate(c.data.tasks[a.id]!, record: history.first);
        await t.pumpAndSettle();
        expect(c.selected!.record!.id, history.first.id);
        expect(c.projection['record:${history.last.id}'], isNull);
        expect(c.projection[id(a)], isNull);
        expect(c.matches, isNot(contains(a.id)));
        expect(c.temporarilyShown, isTrue);
        await tap(t, find.text('临时显示中 · 恢复图层'));
        expect(c.projection['record:${history.first.id}'], isNull);
        expect(c.selected, isNull);
        expect(c.temporarilyShown, isFalse);
        expect(c.layers.shows(CanvasLayer.completed), isFalse);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a hidden completed parent remains as context but drops out of bulk operations',
    (t) async {
      await plans.changeStatus(week, TaskStatus.done);
      final c = await mount(t);
      try {
        c.editor.toggle();
        c.editor.box([id(week), id(a)]);
        expect(c.editor.count, 2);
        c.layers.toggle(CanvasLayer.completed);
        await t.pumpAndSettle();
        expect(card(week), findsOneWidget);
        expect(c.editor.taskIds, {a.id});
        c.editor.box([id(week), id(b)]);
        expect(c.editor.taskIds, {b.id});
        c.layers.reset();
        await t.pumpAndSettle();
        expect(c.editor.taskIds, {b.id});
        expect(c.editor.accepts(c.projection[id(week)]!), isTrue);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'a fitted phone diagram leaves the collapsed navigation controls clear',
    (t) async {
      for (var i = 0; i < 4; i++) {
        await plans.createTask(
          CreateTaskInput(
            title: '临时任务 $i',
            granularity: Granularity.day,
            periodKey: '2026-12-17',
          ),
        );
      }
      await mount(t, mobile: true);
      try {
        await tap(t, find.byTooltip('适合屏幕'));
        final m = map(t);
        final top = t.getTopLeft(key('workspace-canvas')).dy;
        final strip = t.getTopLeft(key('map-toggle')).dy;
        for (final node in m.layout.nodes) {
          final last = MatrixUtils.transformPoint(
            m.camera.value,
            Offset(node.x, node.y + node.height),
          );
          expect(top + last.dy, lessThan(strip));
        }
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'zoom changes information without changing card geometry and keeps quick actions reachable',
    (t) async {
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2026-12-18');
      final c = await mount(t);
      try {
        await tap(t, key('layout-free'));
        final layout = map(t).layout;
        final before = await plans.exportBackup();
        await zoom(t, a, .36);
        expect(key('overview-${id(a)}'), findsOneWidget);
        expect(key('note-${id(a)}'), findsNothing);
        await zoom(t, a, 1);
        expect(key('standard-${id(a)}'), findsOneWidget);
        expect(find.text('顺延1次'), findsOneWidget);
        expect(key('color-${id(a)}'), findsOneWidget);
        await zoom(t, a, 1.6);
        expect(key('close-${id(a)}'), findsOneWidget);
        expect(key('note-${id(a)}'), findsOneWidget);
        expect(map(t).layout, same(layout));
        await tap(t, key('quick-${id(a)}'));
        expect(find.text('修改标题'), findsOneWidget);
        await t.tapAt(const Offset(4, 4));
        await t.pumpAndSettle();
        c.layers.toggle(CanvasLayer.notes);
        c.layers.toggle(CanvasLayer.colors);
        c.layout.toggleGrid();
        await t.pumpAndSettle();
        expect(key('note-${id(a)}'), findsNothing);
        expect(key('color-${id(a)}'), findsNothing);
        expect(key('canvas-grid'), findsOneWidget);
        c.layers.toggle(CanvasLayer.guides);
        await t.pumpAndSettle();
        expect(key('canvas-grid'), findsNothing);
        expect(c.layout.snapToGrid, isTrue);
        expect(map(t).layout, same(layout));
        expect(await plans.exportBackup(), before);
      } finally {
        await close(t);
      }
    },
    variant: windows,
  );

  testWidgets(
    'dense phone overview offers nearby cards and long-press still moves a card at low zoom',
    (t) async {
      final c = await mount(t, mobile: true);
      try {
        await tap(t, key('layout-free'));
        await zoom(t, a, .20);
        final before = await plans.layouts.load('goal');
        await tap(t, card(a));
        expect(find.text('选择附近的卡片'), findsOneWidget);
        await tap(t, key('near-${id(b)}'));
        expect(c.selected!.taskId, b.id);
        Navigator.of(t.element(find.byType(PreviewWorkspace))).pop();
        await t.pumpAndSettle();
        await zoom(t, a, .40);
        final start = t.getCenter(card(a));
        final pointer = await t.startGesture(start);
        await t.pump(const Duration(milliseconds: 350));
        await pointer.moveBy(const Offset(28, 16));
        await t.pump();
        await pointer.up();
        await t.pumpAndSettle();
        final after = await plans.layouts.load('goal');
        expect(
          after.positions[id(a)]!.x - before.positions[id(a)]!.x,
          closeTo(70, .2),
        );
        expect(after.positions[id(b)], before.positions[id(b)]);
        expect(find.text('选择附近的卡片'), findsNothing);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );

  testWidgets(
    'a short landscape and 160 percent phone text keep tools, options and notes accessible',
    (t) async {
      await mount(t, mobile: true);
      try {
        t.view.physicalSize = const Size(320, 568);
        t.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpAndSettle();
        await zoom(t, a, 1.6);
        expect(key('note-${id(a)}'), findsOneWidget);
        await tap(t, key('canvas-layers'));
        await t.ensureVisible(key('layer-notes'));
        await t.pumpAndSettle();
        await tap(t, key('layer-notes'));
        await tap(t, find.byTooltip('关闭图层'));
        expect(key('note-${id(a)}'), findsNothing);
        t.platformDispatcher.clearTextScaleFactorTestValue();
        t.view.physicalSize = const Size(720, 320);
        await t.pumpAndSettle();
        await tap(t, key('workspace-tab-time'));
        final canvas = t.getRect(key('workspace-canvas'));
        for (final name in ['map-toggle', 'canvas-layers']) {
          final button = t.getRect(key(name));
          expect(button.top, greaterThanOrEqualTo(canvas.bottom));
          expect(button.right, lessThan(t.getTopLeft(find.byTooltip('缩小')).dx));
        }
        await tap(t, key('map-toggle'));
        expect(key('map-surface'), findsOneWidget);
        expect(t.getRect(key('map-surface')).bottom, lessThan(canvas.bottom));
        t.view.physicalSize = const Size(600, 286);
        await t.pumpAndSettle();
        expect(key('map-surface'), findsOneWidget);
        await tap(t, key('map-toggle'));
        expect(key('map-surface'), findsNothing);
        expect(t.takeException(), isNull);
      } finally {
        await close(t);
      }
    },
    variant: android,
  );
}
