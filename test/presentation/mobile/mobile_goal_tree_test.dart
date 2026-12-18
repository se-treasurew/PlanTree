import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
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
import 'package:plantree/domain/services/tree_graph_layout_service.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_graph.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_graph_scene.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';

import '../tree_component_host.dart';

void main() {
  Finder key(String value) => find.byKey(ValueKey<String>(value));

  MobileGoalTreeGraph graph(WidgetTester tester) =>
      tester.widget<MobileGoalTreeGraph>(find.byType(MobileGoalTreeGraph));

  MobileGoalTreeScene scene(WidgetTester tester) =>
      tester.widget<MobileGoalTreeScene>(find.byType(MobileGoalTreeScene));

  Future<void> locate(WidgetTester tester, TaskItem task) async {
    await tester.tap(key('mobile_tree_locate'));
    await tester.pumpAndSettle();
    await tester.enterText(key('mobile_tree_locate_query'), task.title);
    await tester.pumpAndSettle();
    final Finder result = key('mobile_tree_locate_result_${task.id}');
    expect(result.hitTestable(), findsOneWidget);
    await tester.tap(result);
    await tester.pumpAndSettle();
  }

  Future<void> selectOrientation(WidgetTester tester, String mode) async {
    await tester.tap(key('mobile_tree_orientation'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_tree_orientation_$mode'));
    await tester.pumpAndSettle();
  }

  Rect treeRect(WidgetTester tester, String taskId) {
    final MobileGoalTreeScene current = scene(tester);
    final TreeGraphNodeLayout node = current.layout.nodes.singleWhere(
      (TreeGraphNodeLayout node) => node.node.task.id == taskId,
    );
    final Offset origin =
        tester.getTopLeft(key('mobile_tree_canvas')) +
        current.viewport.viewportFromScene(Offset(node.x, node.y));
    return origin &
        Size(
          node.width * current.viewport.scale,
          node.height * current.viewport.scale,
        );
  }

  Offset treePoint(WidgetTester tester, String taskId) =>
      treeRect(tester, taskId).center;

  Future<TestGesture> holdNode(WidgetTester tester, Offset position) async {
    final TestGesture finger = await tester.startGesture(position);
    await tester.pump(const Duration(milliseconds: 349));
    expect(key('mobile_tree_drag_feedback'), findsNothing);
    await tester.pump(const Duration(milliseconds: 11));
    expect(key('mobile_tree_drag_feedback'), findsOneWidget);
    return finger;
  }

  Future<TestGesture> grab(WidgetTester tester, TaskItem task) async {
    final Finder title = key('mobile_tree_edit_${task.id}');
    expect(title.hitTestable(), findsOneWidget);
    return holdNode(tester, tester.getCenter(title));
  }

  Future<LocalTaskRepository> pump(
    WidgetTester tester, {
    Future<void> Function(LocalTaskRepository)? seed,
    Size size = const Size(390, 780),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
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
    await seed?.call(tasks);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(
            LocalSettingsRepository(db),
          ),
          localClockProvider.overrideWithValue(() => DateTime(2026, 12, 2)),
        ],
        child: MaterialApp(
          theme: AppTheme.crispLight(),
          builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const MobileWorkspace(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await showTreeComponent(tester, const MobileGoalTree());
    return tasks;
  }

  Future<({TaskItem year, TaskItem month, TaskItem day})> seedTree(
    LocalTaskRepository tasks,
  ) async {
    final TaskItem year = await tasks.createTask(
      const CreateTaskInput(
        title: '年度目标',
        granularity: Granularity.year,
        periodKey: '2026',
      ),
    );
    final TaskItem month = await tasks.createTask(
      CreateTaskInput(
        title: '月度目标',
        granularity: Granularity.month,
        periodKey: '2026-12',
        parentId: year.id,
      ),
    );
    final TaskItem day = await tasks.createTask(
      CreateTaskInput(
        title: '当天计划',
        granularity: Granularity.day,
        periodKey: '2026-12-02',
        parentId: month.id,
      ),
    );
    return (year: year, month: month, day: day);
  }

  Future<TaskItem> seedWideTree(LocalTaskRepository tasks) async {
    late TaskItem lastDay;
    for (int branch = 1; branch <= 3; branch++) {
      final TaskItem year = await tasks.createTask(
        CreateTaskInput(
          title: '年度目标 $branch',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      final TaskItem month = await tasks.createTask(
        CreateTaskInput(
          title: '月度目标 $branch',
          granularity: Granularity.month,
          periodKey: '2026-12',
          parentId: year.id,
        ),
      );
      final TaskItem week = await tasks.createTask(
        CreateTaskInput(
          title: '周目标 $branch',
          granularity: Granularity.week,
          periodKey: '2026-W49',
          parentId: month.id,
        ),
      );
      for (int day = 1; day <= 7; day++) {
        lastDay = await tasks.createTask(
          CreateTaskInput(
            title: '分支 $branch 的日任务 $day',
            granularity: Granularity.day,
            periodKey: '2026-12-02',
            parentId: week.id,
          ),
        );
      }
    }
    return lastDay;
  }

  testWidgets('starts fully expanded and reveals collapsed paths via locator', (
    WidgetTester tester,
  ) async {
    late TaskItem month, day;
    await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        month = tree.month;
        day = tree.day;
      },
    );
    expect(graph(tester).collapsedIds, isEmpty);
    expect(
      scene(tester).layout.nodes.map((item) => item.node.task.id),
      contains(day.id),
    );

    await locate(tester, month);
    await tester.tap(key('mobile_tree_toggle_${month.id}'));
    await tester.pumpAndSettle();
    expect(graph(tester).collapsedIds, contains(month.id));
    expect(
      scene(tester).layout.nodes.map((item) => item.node.task.id),
      isNot(contains(day.id)),
    );

    await locate(tester, day);
    expect(graph(tester).collapsedIds, isNot(contains(month.id)));
    expect(key('mobile_tree_edit_${day.id}').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tree filters share desktop rules', (WidgetTester tester) async {
    late TaskItem archived;
    await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        await tasks.setTaskStatus(
          taskId: tree.month.id,
          status: TaskStatus.done,
        );
        archived = await tasks.createTask(
          const CreateTaskInput(
            title: '已归档目标',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        await tasks.setTaskStatus(taskId: archived.id, status: TaskStatus.done);
      },
    );
    await tester.tap(key('mobile_tree_mode'));
    await tester.pumpAndSettle();
    expect(find.text('已归档目标'), findsOneWidget);

    await tester.tap(key('mobile_tree_filter'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_tree_filter_todoOnly'));
    await tester.pumpAndSettle();
    expect(find.text('已归档目标'), findsNothing);
    expect(find.text('年度目标'), findsOneWidget);
    expect(find.text('月度目标'), findsOneWidget);

    await tester.tap(key('mobile_tree_mode'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_tree_locate'));
    await tester.pumpAndSettle();
    await tester.enterText(key('mobile_tree_locate_query'), archived.title);
    await tester.pumpAndSettle();
    expect(key('mobile_tree_locate_result_${archived.id}'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_tree_mode'));
    await tester.pumpAndSettle();

    await tester.tap(key('mobile_tree_filter'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_tree_filter_linkedOnly'));
    await tester.pumpAndSettle();
    expect(find.text('年度目标'), findsOneWidget);
    expect(find.text('已归档目标'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('filtered empty state offers a reset', (
    WidgetTester tester,
  ) async {
    await pump(tester);
    expect(find.text('创建任务后可以在这里查看上级目标和子任务。'), findsOneWidget);
    await tester.tap(key('mobile_tree_filter'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_tree_filter_linkedOnly'));
    await tester.pumpAndSettle();
    expect(find.text('暂无符合条件的任务节点'), findsOneWidget);
    await tester.tap(key('mobile_tree_filter_clear'));
    await tester.pumpAndSettle();
    expect(find.text('创建任务后可以在这里查看上级目标和子任务。'), findsOneWidget);
  });

  testWidgets('tree nodes support edit, actions, and status toggles', (
    WidgetTester tester,
  ) async {
    late TaskItem year;
    final LocalTaskRepository tasks = await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        year = tree.year;
      },
    );
    await locate(tester, year);
    await tester.tap(key('mobile_tree_edit_${year.id}'));
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);
    expect(key('mobile_task_action_add_child'), findsOneWidget);
    await tester.tap(find.text('编辑任务'));
    await tester.pumpAndSettle();
    expect(key('editor_title_input'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(key('mobile_tree_status_${year.id}'));
    await tester.pumpAndSettle();
    expect((await tasks.getById(year.id))?.isDone, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'graph and list share collapse state and expand-all restores it',
    (WidgetTester tester) async {
      late TaskItem month;
      await pump(
        tester,
        seed: (LocalTaskRepository tasks) async {
          month = (await seedTree(tasks)).month;
        },
      );
      expect(key('mobile_tree_graph'), findsOneWidget);

      await locate(tester, month);
      await tester.tap(key('mobile_tree_toggle_${month.id}'));
      await tester.pumpAndSettle();
      expect(graph(tester).collapsedIds, contains(month.id));

      await tester.tap(key('mobile_tree_mode'));
      await tester.pumpAndSettle();
      expect(key('mobile_tree_list'), findsOneWidget);
      expect(find.text('当天计划'), findsNothing);
      expect(find.text('+1 子任务'), findsOneWidget);

      await tester.tap(key('mobile_tree_mode'));
      await tester.pumpAndSettle();
      expect(graph(tester).collapsedIds, contains(month.id));
      await tester.tap(key('mobile_tree_expand_all'));
      await tester.pumpAndSettle();
      expect(graph(tester).collapsedIds, isEmpty);
      await tester.tap(key('mobile_tree_mode'));
      await tester.pumpAndSettle();
      expect(find.text('当天计划'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('fits a wide forest and pans to a tappable distant leaf', (
    WidgetTester tester,
  ) async {
    late TaskItem lastDay;
    await pump(
      tester,
      size: const Size(360, 720),
      textScale: 1.5,
      seed: (LocalTaskRepository tasks) async {
        lastDay = await seedWideTree(tasks);
      },
    );
    final MobileGoalTreeScene initial = scene(tester);
    final TreeGraphLayoutResult layout = initial.layout;
    expect(layout.nodes, hasLength(30));
    expect(layout.edges, hasLength(27));
    expect(initial.viewport.isOverview, isTrue);
    expect(initial.viewport.scale, lessThan(0.65));
    expect(treeRect(tester, lastDay.id).width, lessThan(56));
    final TestGesture tooSmall = await tester.startGesture(
      treePoint(tester, lastDay.id),
    );
    await tester.pump(const Duration(milliseconds: 360));
    expect(key('mobile_tree_drag_feedback'), findsNothing);
    await tooSmall.cancel();
    final Rect visible = initial.viewport.visibleScene.inflate(0.01);
    expect(visible.contains(Offset.zero), isTrue);
    expect(
      visible.contains(Offset(layout.canvasWidth, layout.canvasHeight)),
      isTrue,
    );
    final TreeGraphNodeLayout last = layout.nodes.reduce(
      (a, b) => a.x > b.x ? a : b,
    );
    expect(last.depth, 3);
    final Offset nodeCenter = Offset(
      last.x + last.width / 2,
      last.y + last.height / 2,
    );
    final Finder canvas = key('mobile_tree_canvas');
    for (int step = 0; step < 3; step++) {
      await tester.tap(key('mobile_tree_zoom_in'));
      await tester.pumpAndSettle();
    }
    final Rect viewport = tester.getRect(canvas);
    Offset point() =>
        viewport.topLeft + scene(tester).viewport.viewportFromScene(nodeCenter);
    expect(viewport.contains(point()), isFalse);
    for (
      int move = 0;
      move < 5 && !viewport.deflate(8).contains(point());
      move++
    ) {
      await tester.dragFrom(
        viewport.centerRight - const Offset(24, 0),
        const Offset(-110, 0),
      );
      await tester.pumpAndSettle();
    }
    expect(viewport.deflate(8).contains(point()), isTrue);
    await tester.tapAt(point());
    await tester.pumpAndSettle();
    final Finder farCard = key('mobile_tree_edit_${last.node.task.id}');
    expect(farCard.hitTestable(), findsOneWidget);
    await tester.tap(farCard);
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑任务'));
    await tester.pumpAndSettle();
    expect(key('editor_title_input').hitTestable(), findsOneWidget);
    expect(
      tester.widget<TextField>(key('editor_title_input')).controller?.text,
      last.node.task.title,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpAndSettle();
    await locate(tester, lastDay);
    expect(key('mobile_tree_edit_${lastDay.id}').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('two fingers keep a stable focal point and buttons share zoom', (
    WidgetTester tester,
  ) async {
    await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        await seedWideTree(tasks);
      },
    );
    final Finder canvas = key('mobile_tree_canvas');
    final Offset origin = tester.getTopLeft(canvas);
    final Offset focal = tester.getCenter(canvas);
    for (int step = 0; step < 3; step++) {
      await tester.tap(key('mobile_tree_zoom_in'));
      await tester.pumpAndSettle();
    }
    final viewport = scene(tester).viewport;
    final TestGesture left = await tester.startGesture(
      focal - const Offset(32, 0),
    );
    final TestGesture right = await tester.startGesture(
      focal + const Offset(32, 0),
    );
    // Exceed the recognizer's start threshold before measuring the focal point.
    await left.moveBy(const Offset(-36, 0));
    await right.moveBy(const Offset(36, 0));
    await tester.pump();
    final double initialScale = viewport.scale;
    final Offset focalLocal = focal - origin;
    final Offset sceneAtFocal = viewport.sceneFromViewport(focalLocal);

    await left.moveBy(const Offset(-32, 0));
    await right.moveBy(const Offset(32, 0));
    await tester.pump();
    expect(viewport.scale, greaterThan(initialScale));
    expect(
      (viewport.viewportFromScene(sceneAtFocal) - focalLocal).distance,
      lessThan(2.0),
    );
    await left.up();
    await right.up();
    await tester.pumpAndSettle();

    final double pinched = viewport.scale;
    await tester.tap(key('mobile_tree_zoom_out'));
    await tester.pumpAndSettle();
    expect(viewport.scale, lessThan(pinched));
    await tester.tap(key('mobile_tree_graph_reset'));
    await tester.pumpAndSettle();
    expect(viewport.isOverview, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('automatic layout rotates and a manual direction survives remounting', (
    WidgetTester tester,
  ) async {
    late TaskItem month;
    await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        month = (await seedTree(tasks)).month;
      },
    );
    expect(scene(tester).layout.orientation, TreeGraphOrientation.vertical);
    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpAndSettle();
    expect(scene(tester).layout.orientation, TreeGraphOrientation.horizontal);
    expect(scene(tester).viewport.isOverview, isTrue);
    final Rect canvas = tester.getRect(key('mobile_tree_canvas'));
    final Rect fit = tester.getRect(key('mobile_tree_graph_reset'));
    expect(fit.right, lessThanOrEqualTo(canvas.right));
    expect(fit.bottom, lessThanOrEqualTo(canvas.bottom));
    expect(fit.width, greaterThanOrEqualTo(48));
    expect(fit.height, greaterThanOrEqualTo(48));

    await locate(tester, month);
    await selectOrientation(tester, 'vertical');
    expect(scene(tester).layout.orientation, TreeGraphOrientation.vertical);
    expect(key('mobile_tree_edit_${month.id}').hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(390, 780);
    await tester.pumpAndSettle();
    expect(key('mobile_tree_edit_${month.id}').hitTestable(), findsOneWidget);

    Navigator.of(tester.element(find.byType(MobileGoalTree))).pop();
    await tester.pumpAndSettle();
    await showTreeComponent(tester, const MobileGoalTree());
    tester.view.physicalSize = const Size(640, 360);
    await tester.pumpAndSettle();
    expect(scene(tester).layout.orientation, TreeGraphOrientation.vertical);
    await selectOrientation(tester, 'automatic');
    expect(scene(tester).layout.orientation, TreeGraphOrientation.horizontal);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long hold moves a subtree across periods and undo restores it', (
    WidgetTester tester,
  ) async {
    late TaskItem year, month, day, newParent;
    final LocalTaskRepository tasks = await pump(
      tester,
      size: const Size(700, 920),
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        (year, month, day) = (tree.year, tree.month, tree.day);
        newParent = await tasks.createTask(
          const CreateTaskInput(
            title: '跨年目标',
            granularity: Granularity.year,
            periodKey: '2025',
          ),
        );
        await tasks.createTask(
          CreateTaskInput(
            title: '新父节点原有的计划',
            granularity: Granularity.month,
            periodKey: '2025-12',
            parentId: newParent.id,
          ),
        );
      },
    );
    await locate(tester, newParent);
    await tester.tap(key('mobile_tree_toggle_${newParent.id}'));
    await tester.pumpAndSettle();
    expect(graph(tester).collapsedIds, contains(newParent.id));
    await locate(tester, month);
    await tester.tap(key('mobile_tree_zoom_in'));
    await tester.pumpAndSettle();
    final TestGesture finger = await grab(tester, month);
    await finger.moveTo(treePoint(tester, day.id));
    await tester.pump();
    expect(key('mobile_tree_drag_target_${day.id}'), findsNothing);
    await finger.moveTo(treePoint(tester, newParent.id));
    await tester.pump();
    expect(key('mobile_tree_drag_target_${newParent.id}'), findsOneWidget);
    expect(find.textContaining('跨周期'), findsOneWidget);
    expect((await tasks.getById(month.id))?.parentId, year.id);
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, newParent.id);
    expect((await tasks.getById(day.id))?.parentId, month.id);
    expect(graph(tester).collapsedIds, isNot(contains(newParent.id)));
    expect(key('mobile_tree_edit_${month.id}').hitTestable(), findsOneWidget);

    await tester.tap(key('snackbar_action_button'));
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, year.id);
    expect((await tasks.getById(day.id))?.parentId, month.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid releases, a second finger and rotation cancel a drag', (
    WidgetTester tester,
  ) async {
    late TaskItem year, month, day;
    final LocalTaskRepository tasks = await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        (year, month, day) = (tree.year, tree.month, tree.day);
      },
    );
    await locate(tester, month);
    TestGesture finger = await grab(tester, month);
    await finger.moveTo(treePoint(tester, day.id));
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, year.id);

    finger = await grab(tester, month);
    await finger.moveTo(tester.getCenter(key('mobile_tree_detach_drop_zone')));
    await tester.pump();
    final TestGesture second = await tester.startGesture(
      treePoint(tester, year.id),
    );
    await tester.pump();
    expect(key('mobile_tree_drag_feedback'), findsNothing);
    await second.up();
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, year.id);

    await locate(tester, month);
    finger = await grab(tester, month);
    await finger.moveTo(tester.getCenter(key('mobile_tree_detach_drop_zone')));
    await finger.cancel();
    await tester.pumpAndSettle();
    expect(key('mobile_tree_drag_feedback'), findsNothing);
    expect((await tasks.getById(month.id))?.parentId, year.id);

    await locate(tester, month);
    finger = await grab(tester, month);
    tester.view.physicalSize = const Size(640, 360);
    await tester.pump();
    expect(key('mobile_tree_drag_feedback'), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, year.id);
    expect(key('snackbar_action_button'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'detach drop and the parent picker write through the same workflow',
    (WidgetTester tester) async {
      late TaskItem year, month;
      final LocalTaskRepository tasks = await pump(
        tester,
        seed: (LocalTaskRepository tasks) async {
          final tree = await seedTree(tasks);
          (year, month) = (tree.year, tree.month);
        },
      );
      await locate(tester, month);
      final TestGesture finger = await grab(tester, month);
      await finger.moveTo(
        tester.getCenter(key('mobile_tree_detach_drop_zone')),
      );
      await finger.up();
      await tester.pumpAndSettle();
      expect((await tasks.getById(month.id))?.parentId, isNull);

      await tester.tap(key('mobile_tree_mode'));
      await tester.pumpAndSettle();
      await tester.tap(key('mobile_tree_menu_${month.id}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('更换父任务'));
      await tester.pumpAndSettle();
      await tester.tap(key('reparent_option_${year.id}'));
      await tester.pumpAndSettle();
      expect((await tasks.getById(month.id))?.parentId, year.id);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'edge panning retargets a drag after its source leaves the canvas',
    (WidgetTester tester) async {
      late TaskItem month, distantParent;
      final LocalTaskRepository tasks = await pump(
        tester,
        seed: (LocalTaskRepository tasks) async {
          month = (await seedTree(tasks)).month;
          for (int year = 2027; year <= 2029; year++) {
            distantParent = await tasks.createTask(
              CreateTaskInput(
                title: '目标 $year',
                granularity: Granularity.year,
                periodKey: '$year',
              ),
            );
          }
        },
      );
      await locate(tester, month);
      final Rect canvas = tester.getRect(key('mobile_tree_canvas'));
      final Offset initial = treePoint(tester, distantParent.id);
      expect(canvas.contains(initial), isFalse);
      final TestGesture finger = await grab(tester, month);
      await finger.moveTo(Offset(canvas.right - 20, initial.dy));
      final Finder target = key('mobile_tree_drag_target_${distantParent.id}');
      for (int frame = 0; frame < 160 && target.evaluate().isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(target, findsOneWidget);
      expect(canvas.contains(treePoint(tester, month.id)), isFalse);
      await finger.up();
      await tester.pumpAndSettle();
      expect((await tasks.getById(month.id))?.parentId, distantParent.id);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('undo refuses to replace an intervening parent change', (
    WidgetTester tester,
  ) async {
    late TaskItem month, other;
    final LocalTaskRepository tasks = await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        month = (await seedTree(tasks)).month;
        other = await tasks.createTask(
          const CreateTaskInput(
            title: '另一个父任务',
            granularity: Granularity.year,
            periodKey: '2027',
          ),
        );
      },
    );
    await locate(tester, month);
    final TestGesture finger = await grab(tester, month);
    await finger.moveTo(tester.getCenter(key('mobile_tree_detach_drop_zone')));
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, isNull);

    await tasks.reparentTask(taskId: month.id, newParentId: other.id);
    await tester.pumpAndSettle();
    await tester.tap(key('snackbar_action_button'));
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, other.id);
    expect(find.textContaining('上级目标已变化'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a readable full overview can reparent and undo at fit scale', (
    WidgetTester tester,
  ) async {
    late TaskItem year, month, newParent;
    final LocalTaskRepository tasks = await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        (year, month) = (tree.year, tree.month);
        newParent = await tasks.createTask(
          const CreateTaskInput(
            title: '另一个年度目标',
            granularity: Granularity.year,
            periodKey: '2027',
          ),
        );
        await tasks.createTask(
          const CreateTaskInput(
            title: '第三个年度目标',
            granularity: Granularity.year,
            periodKey: '2028',
          ),
        );
      },
    );
    final viewport = scene(tester).viewport;
    final double scale = viewport.scale;
    expect(scale, lessThan(1));
    expect(viewport.isOverview, isTrue);
    expect(key('mobile_tree_edit_${month.id}'), findsNothing);
    final TestGesture cancelled = await holdNode(
      tester,
      treePoint(tester, month.id),
    );
    await cancelled.moveTo(treePoint(tester, newParent.id));
    await tester.pump();
    final TestGesture second = await tester.startGesture(const Offset(8, 8));
    await tester.pump();
    expect(key('mobile_tree_drag_feedback'), findsNothing);
    await second.up();
    await cancelled.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, year.id);

    final TestGesture finger = await holdNode(
      tester,
      treePoint(tester, month.id),
    );
    await finger.moveTo(treePoint(tester, newParent.id));
    await tester.pump();
    expect(key('mobile_tree_drag_target_${newParent.id}'), findsOneWidget);
    expect(find.textContaining(newParent.title), findsOneWidget);
    expect(find.textContaining('跨周期'), findsOneWidget);
    expect(viewport.scale, scale);
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, newParent.id);
    expect(viewport.isOverview, isTrue);
    expect(viewport.scale, closeTo(scale, 1e-6));

    await tester.tap(key('snackbar_action_button'));
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, year.id);
    expect(viewport.isOverview, isTrue);
    expect(viewport.scale, closeTo(scale, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'compact drag can auto-pan to an offscreen parent without zooming',
    (WidgetTester tester) async {
      late TaskItem month, distantParent;
      final LocalTaskRepository tasks = await pump(
        tester,
        seed: (LocalTaskRepository tasks) async {
          month = (await seedTree(tasks)).month;
          for (int year = 2027; year <= 2028; year++) {
            distantParent = await tasks.createTask(
              CreateTaskInput(
                title: '年度目标 $year',
                granularity: Granularity.year,
                periodKey: '$year',
              ),
            );
          }
        },
      );
      for (int step = 0; step < 3; step++) {
        await tester.tap(key('mobile_tree_zoom_in'));
        await tester.pumpAndSettle();
      }
      final viewport = scene(tester).viewport;
      final double scale = viewport.scale;
      final Rect canvas = tester.getRect(key('mobile_tree_canvas'));
      await tester.dragFrom(canvas.center, const Offset(90, 0));
      await tester.pumpAndSettle();
      final Offset distant = treePoint(tester, distantParent.id);
      expect(scale, lessThan(1));
      expect(viewport.isOverview, isFalse);
      expect(canvas.contains(distant), isFalse);
      expect(canvas.contains(treePoint(tester, month.id)), isTrue);

      final TestGesture finger = await holdNode(
        tester,
        treePoint(tester, month.id),
      );
      await finger.moveTo(Offset(canvas.right - 38, distant.dy));
      final Finder target = key('mobile_tree_drag_target_${distantParent.id}');
      bool sourceStillVisible() => canvas.contains(treePoint(tester, month.id));
      for (
        int frame = 0;
        frame < 160 && (target.evaluate().isEmpty || sourceStillVisible());
        frame++
      ) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(target, findsOneWidget);
      expect(sourceStillVisible(), isFalse);
      expect(viewport.scale, scale);
      await finger.up();
      await tester.pumpAndSettle();
      expect((await tasks.getById(month.id))?.parentId, distantParent.id);
      expect(viewport.scale, closeTo(scale, 1e-6));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact drop rejects ambiguous margins and the current parent', (
    WidgetTester tester,
  ) async {
    late TaskItem day, currentParent;
    final List<TaskItem> months = <TaskItem>[];
    final LocalTaskRepository tasks = await pump(
      tester,
      size: const Size(760, 380),
      seed: (LocalTaskRepository tasks) async {
        final TaskItem year = await tasks.createTask(
          const CreateTaskInput(
            title: '年度目标',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        for (int i = 1; i <= 8; i++) {
          months.add(
            await tasks.createTask(
              CreateTaskInput(
                title: '第 $i 个月',
                granularity: Granularity.month,
                periodKey: '2026-0$i',
                parentId: year.id,
              ),
            ),
          );
        }
        currentParent = months.last;
        day = await tasks.createTask(
          CreateTaskInput(
            title: '日任务',
            granularity: Granularity.day,
            periodKey: '2026-08-02',
            parentId: currentParent.id,
          ),
        );
      },
    );
    final Rect first = treeRect(tester, months[0].id);
    final Rect second = treeRect(tester, months[1].id);
    final Rect previous = treeRect(tester, months[6].id);
    final Rect current = treeRect(tester, currentParent.id);
    final Rect firstTouch = first.inflate((48 - first.height) / 2);
    final Rect secondTouch = second.inflate((48 - second.height) / 2);
    final Offset ambiguous = Offset(
      first.center.dx,
      (first.bottom + second.top) / 2,
    );
    final Offset invalid = current.topCenter + const Offset(0, 1);
    expect(first.width, greaterThanOrEqualTo(56));
    expect(first.height, inInclusiveRange(24, 47));
    expect(
      firstTouch.contains(ambiguous) && secondTouch.contains(ambiguous),
      isTrue,
    );
    expect(
      previous.inflate((48 - previous.height) / 2).contains(invalid),
      isTrue,
    );

    final TestGesture finger = await holdNode(
      tester,
      treePoint(tester, day.id),
    );
    await finger.moveTo(first.center);
    await tester.pump();
    expect(key('mobile_tree_drag_target_${months[0].id}'), findsOneWidget);
    await finger.moveTo(ambiguous);
    await tester.pump();
    expect(key('mobile_tree_drag_target_${months[0].id}'), findsNothing);
    expect(key('mobile_tree_drag_target_${months[1].id}'), findsNothing);
    await finger.moveTo(invalid);
    await tester.pump();
    expect(key('mobile_tree_drag_target_${currentParent.id}'), findsNothing);
    expect(key('mobile_tree_drag_target_${months[6].id}'), findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(day.id))?.parentId, currentParent.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the landscape detach target floats at top-center without resizing canvas', (
    WidgetTester tester,
  ) async {
    late TaskItem month;
    final LocalTaskRepository tasks = await pump(
      tester,
      size: const Size(640, 360),
      seed: (LocalTaskRepository tasks) async {
        month = (await seedTree(tasks)).month;
      },
    );
    final Rect before = tester.getRect(key('mobile_tree_canvas'));
    expect(scene(tester).viewport.scale, lessThan(1));
    final TestGesture finger = await holdNode(
      tester,
      treePoint(tester, month.id),
    );
    final Rect drop = tester.getRect(key('mobile_tree_detach_drop_zone'));
    expect(drop.bottom, lessThanOrEqualTo(before.top + 1));
    expect(drop.width, greaterThanOrEqualTo(48));
    expect(drop.height, greaterThanOrEqualTo(48));
    expect(tester.getRect(key('mobile_tree_canvas')), before);
    await finger.moveTo(drop.center);
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(month.id))?.parentId, isNull);
    expect(scene(tester).viewport.isOverview, isTrue);
    expect(tester.getRect(key('mobile_tree_canvas')), before);
    expect(tester.takeException(), isNull);
  });
}
