import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/domain/models/canvas_layer.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/presentation/views/planning_preview/preview_canvas.dart';
import 'package:plantree/presentation/views/planning_preview/preview_controller.dart';
import 'package:plantree/presentation/views/planning_preview/preview_node.dart';
import 'package:plantree/presentation/views/planning_preview/preview_scene.dart';
import 'package:plantree/presentation/views/planning_preview/preview_scene_painter.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_map.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_map_geometry.dart';
import 'package:plantree/presentation/views/planning_preview/workspace_time_drop_bar.dart';

Finder _key(String key) => find.byKey(ValueKey(key));
const _middle = 'task:t250';
final _today = DateTime(2026, 12, 17);

class _Fixture {
  _Fixture(this.t);
  final WidgetTester t;
  late final WorkspaceTreeController c;
  late final LocalPlanningRepository repo;
  final opens = <String>[];
  WorkspaceMap get map => t.widget<WorkspaceMap>(find.byType(WorkspaceMap));
  PreviewScene get scene => t.widget<PreviewScene>(find.byType(PreviewScene));
  Offset get center => t.getCenter(_key('workspace-canvas'));

  Offset position(String id) {
    final n = scene.index.card(id)!;
    return t.getTopLeft(_key('workspace-canvas')) +
        MatrixUtils.transformPoint(
          map.camera.value,
          Offset(n.x + n.width / 2, n.y + n.height / 2),
        );
  }

  Future<void> mount({
    bool free = false,
    bool time = false,
    bool parent = false,
    bool bar = false,
  }) async {
    final phone = defaultTargetPlatform == TargetPlatform.android;
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = phone ? const Size(390, 800) : const Size(1100, 800);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    repo = LocalPlanningRepository(db, clock: () => _today);
    final snapshot = PlanningSnapshot(
      tasks: [
        // The time projection only shows days with a task or a history entry.
        if (time)
          const TaskItem(
            id: 'next',
            title: '次日已有安排',
            granularity: Granularity.day,
            periodKey: '2026-12-18',
            originalPeriodKey: '2026-12-18',
            sortOrder: 1,
            createdAtUtcMs: 1,
            updatedAtUtcMs: 1,
          ),
        if (parent)
          const TaskItem(
            id: 'm',
            title: '层级目标',
            granularity: Granularity.month,
            periodKey: '2026-12',
            originalPeriodKey: '2026-12',
            sortOrder: -1,
            createdAtUtcMs: 1,
            updatedAtUtcMs: 1,
          ),
        for (var i = 0; i < 500; i++)
          TaskItem(
            id: 't$i',
            color: i == 250 ? TaskColor.values.first : null,
            title: '样本任务 $i',
            granularity: Granularity.day,
            periodKey: '2026-12-17',
            originalPeriodKey: '2026-12-17',
            sortOrder: i.toDouble(),
            createdAtUtcMs: 1,
            updatedAtUtcMs: 1,
          ),
      ],
      today: _today,
      isLocal: true,
      readOnly: false,
    );
    c = WorkspaceTreeController(
      snapshot,
      workspace: repo,
      anchor: _today,
      openCalendar: (_) {},
      openClassic: () {},
      openSettings: () {},
    );
    if (time) c.switchPerspective(TreePerspective.time);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.crispLight().copyWith(platform: defaultTargetPlatform),
        home: Scaffold(
          body: Column(
            children: [
              if (bar)
                WorkspaceTimeDropBar(
                  controller: c,
                  child: const SizedBox(height: 76, width: double.infinity),
                ),
              Expanded(
                child: ListenableBuilder(
                  listenable: c,
                  builder: (_, _) => PreviewCanvas(
                    controller: c,
                    wide: !phone,
                    onOpen: (node) {
                      opens.add(node.nodeId);
                      c.select(node);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    if (free) {
      await c.layout.setFree(true, compactWidth: phone ? 390 : null);
      await t.pumpAndSettle();
      expect(c.layout.active, true);
    }
    await zoom(.06);
  }

  Future<void> zoom(double factor, {String id = _middle}) async {
    final n = scene.index.card(id)!;
    map.camera.value = WorkspaceMapGeometry.centerOn(
      Offset(n.x + n.width / 2, n.y + n.height / 2),
      factor,
      t.getSize(_key('workspace-canvas')),
    );
    await t.pumpAndSettle();
  }

  Future<void> close() async {
    await t.pumpWidget(const SizedBox.shrink());
    c.dispose();
    await t.pumpAndSettle();
  }
}

void main() {
  final phone = TargetPlatformVariant.only(TargetPlatform.android);
  final desktop = TargetPlatformVariant.only(TargetPlatform.windows);
  for (final time in [false, true]) {
    testWidgets(
      'dense ${time ? 'time' : 'goal'} view draws markers, picks nearby and restores full cards',
      (t) async {
        final f = _Fixture(t);
        await f.mount(time: time);
        try {
          expect(_key('canvas-markers'), findsOneWidget);
          expect(find.byType(PreviewNode), findsNothing);
          final before = f.scene.index;
          final painter =
              t.widget<CustomPaint>(_key('canvas-markers')).painter!
                  as SceneMarkers;
          expect(painter.nodes.length, inInclusiveRange(64, 250));
          await t.tapAt(f.center);
          await t.pumpAndSettle();
          expect(find.text('选择附近的卡片'), findsOneWidget);
          await t.tap(_key('near-$_middle'));
          await t.pumpAndSettle();
          expect(f.opens, [_middle]);
          await f.zoom(1);
          expect(_key('canvas-markers'), findsNothing);
          expect(_key('open-$_middle'), findsOneWidget);
          expect(find.byType(PreviewNode).evaluate().length, lessThan(24));
          expect(f.scene.index, same(before));
        } finally {
          await f.close();
        }
      },
      variant: phone,
    );
  }

  testWidgets(
    'panning reuses only visible cards and does not reuse an obsolete layer index',
    (t) async {
      final f = _Fixture(t);
      await f.mount(free: true);
      try {
        await f.zoom(.75);
        final s = f.scene.index;
        final node = t.widget<PreviewNode>(
          find.ancestor(
            of: _key('open-$_middle'),
            matching: find.byType(PreviewNode),
          ),
        );
        final camera = f.map.camera;
        camera.value = camera.value.clone()..translateByDouble(0, -12, 0, 1);
        await t.pumpAndSettle();
        expect(f.scene.index, same(s));
        expect(
          t.widget<PreviewNode>(
            find.ancestor(
              of: _key('open-$_middle'),
              matching: find.byType(PreviewNode),
            ),
          ),
          same(node),
        );
        await f.zoom(.75, id: 'task:t410');
        expect(_key('open-$_middle'), findsNothing);
        expect(_key('port-$_middle'), findsNothing);
        expect(_key('port-task:t410'), findsOneWidget);
        f.c.layers.toggle(CanvasLayer.links);
        await t.pumpAndSettle();
        expect(f.scene.index, isNot(same(s)));
        expect(f.scene.index.layout.edges, isEmpty);
        expect(f.map.layout.edges, isEmpty);
        f.c.layers.toggle(CanvasLayer.links);
        await t.pumpAndSettle();
        expect(f.scene.index.layout.edges.length, 500);
        expect(_key('open-task:t410'), findsOneWidget);
      } finally {
        await f.close();
      }
    },
    variant: desktop,
  );

  testWidgets(
    'dense free layout keeps nearby picking and single-finger panning',
    (t) async {
      final f = _Fixture(t);
      await f.mount(free: true);
      try {
        final before = f.c.layout.board;
        final camera = f.map.camera.value.clone();
        await t.dragFrom(f.center, const Offset(15, -112));
        await t.pumpAndSettle();
        expect(f.map.camera.value, isNot(camera));
        expect(f.c.layout.board, same(before));
        expect(f.opens, isEmpty);
        await f.zoom(.06);
        await t.tapAt(f.center);
        await t.pumpAndSettle();
        await t.tap(_key('near-$_middle'));
        await t.pumpAndSettle();
        expect(f.opens, [_middle]);
        expect(_key('port-$_middle'), findsOneWidget);
        expect(_key('port-task:t251'), findsNothing);
        await f.zoom(.5);
        expect(_key('port-task:t251'), findsOneWidget);
      } finally {
        await f.close();
      }
    },
    variant: phone,
  );

  testWidgets(
    'a marker moves on touch hold and can be undone without touching task data',
    (t) async {
      final f = _Fixture(t);
      await f.mount(free: true);
      try {
        final initial = f.c.layout.board!.positions;
        final anchor = initial[_middle]!;
        final gesture = await t.startGesture(f.center);
        await t.pump(const Duration(milliseconds: 340));
        expect(f.c.layout.motion.value?.ids, {_middle});
        await gesture.moveBy(const Offset(36, 18));
        await t.pump();
        expect(f.c.layout.motion.value!.dx, closeTo(600, .1));
        await gesture.up();
        await t.pumpAndSettle();
        expect(
          f.c.layout.board!.positions[_middle]!.x,
          closeTo(anchor.x + 600, .1),
        );
        expect(f.c.layout.board!.positions['task:t251'], initial['task:t251']);
        expect(f.opens, isEmpty);
        expect(find.text('选择附近的卡片'), findsNothing);
        await f.c.layout.reverse();
        await t.pumpAndSettle();
        expect(f.c.layout.board!.positions, initial);
        expect(f.c.data.tasks['t250']!.parentId, isNull);
        expect(f.c.data.tasks['t250']!.updatedAtUtcMs, 1);
      } finally {
        await f.close();
      }
    },
    variant: phone,
  );

  testWidgets('second finger cancels a marker drag without choosing a card', (
    t,
  ) async {
    final f = _Fixture(t);
    await f.mount(free: true);
    try {
      final before = f.c.layout.board;
      final first = await t.startGesture(f.center);
      await t.pump(const Duration(milliseconds: 330));
      expect(f.c.layout.motion.value, isNotNull);
      final second = await t.startGesture(f.center + const Offset(30, 15));
      await t.pump();
      await first.moveBy(const Offset(-10, 0));
      await second.moveBy(const Offset(10, 0));
      await second.up();
      await first.up();
      await t.pumpAndSettle();
      expect(f.c.layout.motion.value, isNull);
      expect(f.c.layout.board, same(before));
      expect(f.opens, isEmpty);
      expect(find.text('选择附近的卡片'), findsNothing);
    } finally {
      await f.close();
    }
  }, variant: phone);

  testWidgets('mouse pans over empty space but can move an unlocked marker', (
    t,
  ) async {
    final f = _Fixture(t);
    await f.mount(free: true);
    try {
      final before = f.c.layout.board!.positions[_middle]!;
      final camera = f.map.camera.value.clone();
      await t.dragFrom(
        f.center + const Offset(-100, 0),
        const Offset(80, 70),
        kind: PointerDeviceKind.mouse,
      );
      await t.pumpAndSettle();
      expect(f.map.camera.value, isNot(camera));
      expect(f.c.layout.board!.positions[_middle], before);
      await f.zoom(.06);
      await t.dragFrom(
        f.center,
        const Offset(30, 12),
        kind: PointerDeviceKind.mouse,
      );
      await t.pumpAndSettle();
      expect(
        f.c.layout.board!.positions[_middle]!.x,
        closeTo(before.x + 500, .2),
      );
      expect(f.opens, isEmpty);
    } finally {
      await f.close();
    }
  }, variant: desktop);
  testWidgets(
    'desktop dragging a small goal marker resolves the target at release',
    (t) async {
      final f = _Fixture(t);
      await f.mount(parent: true);
      try {
        final parent = f.scene.index.card('task:m')!;
        final candidates =
            f.map.layout.nodes
                .where((n) => n.node.task?.granularity == Granularity.day)
                .toList()
              ..sort(
                (a, b) =>
                    (a.y - parent.y).abs().compareTo((b.y - parent.y).abs()),
              );
        final first = candidates[20].node;
        await f.zoom(.05, id: first.nodeId);
        expect(_key('canvas-markers'), findsOneWidget);
        final pos = f.position('task:m');
        final drag = await t.startGesture(
          f.center,
          kind: PointerDeviceKind.mouse,
        );
        await drag.moveBy(const Offset(16, 0));
        await t.pump();
        expect(find.text('改挂 · ${first.title}'), findsOneWidget);
        await drag.moveTo(pos);
        await t.pump();
        await drag.up();
        await t.pumpAndSettle();
        expect(find.text('确认改挂'), findsOneWidget);
        expect(
          find.textContaining('将「${first.title}」移至「层级目标」'),
          findsOneWidget,
        );
        await t.tap(find.text('取消'));
        await t.pumpAndSettle();
        expect(f.c.data.tasks[first.taskId]!.parentId, isNull);
        expect(f.opens, isEmpty);
      } finally {
        await f.close();
      }
    },
    variant: desktop,
  );

  testWidgets('small phone time markers can still use the date drop bar', (
    t,
  ) async {
    final f = _Fixture(t);
    await f.mount(time: true, bar: true);
    try {
      final drag = await t.startGesture(f.center);
      await t.pump(const Duration(milliseconds: 360));
      expect(f.c.draggingTime.value?.id, 't250');
      final place = _key('time-drop-2026-12-18');
      expect(place, findsOneWidget);
      await drag.moveTo(t.getCenter(place));
      await t.pump();
      await drag.up();
      await t.pumpAndSettle();
      expect(find.text('确认改期'), findsOneWidget);
      expect(find.textContaining('从 2026-12-17 改至 2026-12-18'), findsOneWidget);
      await t.tap(find.text('取消'));
      await t.pumpAndSettle();
      expect(f.c.draggingTime.value, isNull);
      expect(f.c.data.tasks['t250']!.periodKey, '2026-12-17');
      expect(f.opens, isEmpty);
    } finally {
      await f.close();
    }
  }, variant: phone);

  testWidgets(
    'automatic time marker drop resolves the same-scale target task date',
    (t) async {
      final f = _Fixture(t);
      await f.mount(time: true);
      try {
        final next = f.map.layout.nodes.singleWhere(
          (n) => n.node.task?.periodKey == '2026-12-18',
        );
        expect(
          f.map.layout.nodes.any((n) => n.node.kind == DisplayKind.period),
          isFalse,
        );
        final tasks =
            f.map.layout.nodes.where((n) => n.node.task != null).toList()..sort(
              (a, b) => (a.y - next.y).abs().compareTo((b.y - next.y).abs()),
            );
        final first = tasks[24].node;
        await f.zoom(.05, id: first.nodeId);
        expect(_key('canvas-markers'), findsOneWidget);
        final dest = f.position(next.node.nodeId);
        final drag = await t.startGesture(f.center);
        await t.pump(const Duration(milliseconds: 360));
        expect(f.c.draggingTime.value?.id, first.taskId);
        await drag.moveTo(dest);
        await t.pump();
        await drag.up();
        await t.pumpAndSettle();
        expect(find.text('确认改期'), findsOneWidget);
        expect(
          find.textContaining('从 2026-12-17 改至 2026-12-18'),
          findsOneWidget,
        );
        await t.tap(find.text('取消'));
        await t.pumpAndSettle();
        expect(f.opens, isEmpty);
        expect(f.c.draggingTime.value, isNull);
      } finally {
        await f.close();
      }
    },
    variant: phone,
  );
  testWidgets(
    'a layer change invalidates cached marker colors without moving tasks',
    (t) async {
      final f = _Fixture(t);
      await f.mount(free: true);
      try {
        final before = f.c.layout.board;
        SceneMarkers painter() =>
            t.widget<CustomPaint>(_key('canvas-markers')).painter!
                as SceneMarkers;
        final point = f.scene.index.card(_middle)!.node;
        final color = painter().colorFor(point);
        final camera = f.map.camera;
        camera.value = camera.value.clone()..translateByDouble(0, -40, 0, 1);
        await t.pumpAndSettle();
        expect(painter().colorFor(point), color);
        f.c.layers.toggle(CanvasLayer.colors);
        await t.pumpAndSettle();
        expect(painter().colorFor(point), isNot(color));
        f.c.layers.toggle(CanvasLayer.colors);
        await t.pumpAndSettle();
        expect(painter().colorFor(point), color);
        expect(f.c.layout.board, same(before));
      } finally {
        await f.close();
      }
    },
    variant: desktop,
  );

  testWidgets(
    'two fingers can zoom out of markers, with no selection or drag',
    (t) async {
      final f = _Fixture(t);
      await f.mount(free: true);
      try {
        final before = f.c.layout.board;
        final c = f.center;
        final first = await t.startGesture(c - const Offset(20, 0));
        final second = await t.startGesture(c + const Offset(20, 0));
        for (var i = 1; i < 8; i++) {
          await first.moveTo(c - Offset(20 + i * 21, 0));
          await second.moveTo(c + Offset(20 + i * 21, 0));
          await t.pump(const Duration(milliseconds: 16));
        }
        await first.up();
        await second.up();
        await t.pumpAndSettle();
        expect(f.map.camera.value.getMaxScaleOnAxis(), greaterThan(.16));
        expect(_key('canvas-markers'), findsNothing);
        expect(f.c.layout.board, same(before));
        expect(f.c.layout.dragging, isFalse);
        expect(f.opens, isEmpty);
        expect(find.text('选择附近的卡片'), findsNothing);
      } finally {
        await f.close();
      }
    },
    variant: phone,
  );
}
