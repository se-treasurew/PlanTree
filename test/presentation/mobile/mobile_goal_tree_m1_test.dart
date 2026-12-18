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
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/tree_graph_layout_service.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_graph.dart';
import 'package:plantree/presentation/mobile/mobile_goal_tree_graph_scene.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';

import '../tree_component_host.dart';

void main() {
  Finder key(String value) => find.byKey(ValueKey<String>(value));

  MobileGoalTreeGraph graph(WidgetTester tester) =>
      tester.widget<MobileGoalTreeGraph>(find.byType(MobileGoalTreeGraph));

  MobileGoalTreeScene scene(WidgetTester tester) =>
      tester.widget<MobileGoalTreeScene>(find.byType(MobileGoalTreeScene));

  Offset treePoint(WidgetTester tester, String taskId) {
    final MobileGoalTreeScene current = scene(tester);
    final TreeGraphNodeLayout node = current.layout.nodes.singleWhere(
      (TreeGraphNodeLayout item) => item.node.task.id == taskId,
    );
    final Offset origin =
        tester.getTopLeft(key('mobile_tree_canvas')) +
        current.viewport.viewportFromScene(Offset(node.x, node.y));
    return (origin &
            Size(
              node.width * current.viewport.scale,
              node.height * current.viewport.scale,
            ))
        .center;
  }

  Future<LocalTaskRepository> pump(
    WidgetTester tester, {
    Future<void> Function(LocalTaskRepository)? seed,
    Size size = const Size(390, 780),
    bool openTree = true,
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
          home: const MobileWorkspace(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (openTree) {
      await showTreeComponent(tester, const MobileGoalTree());
    }
    return tasks;
  }

  testWidgets('checkbox exposes genuine 48x48 hit target on graph and list', (
    WidgetTester tester,
  ) async {
    late TaskItem year;
    final LocalTaskRepository tasks = await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        year = await tasks.createTask(
          const CreateTaskInput(
            title: '年度主目标',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
      },
    );

    final Finder graphCheck = key('mobile_tree_status_${year.id}');
    final Rect graphRect = tester.getRect(graphCheck);
    expect(graphRect.width, greaterThanOrEqualTo(48));
    expect(graphRect.height, greaterThanOrEqualTo(48));
    await tester.tapAt(graphRect.topLeft + const Offset(4, 4));
    await tester.pumpAndSettle();
    expect((await tasks.getById(year.id))?.isDone, isTrue);

    await tester.tap(key('mobile_tree_mode'));
    await tester.pumpAndSettle();
    final Finder listCheck = key('mobile_tree_status_${year.id}');
    final Rect listRect = tester.getRect(listCheck);
    expect(listRect.width, greaterThanOrEqualTo(48));
    expect(listRect.height, greaterThanOrEqualTo(48));
    await tester.tapAt(listRect.bottomRight - const Offset(4, 4));
    await tester.pumpAndSettle();
    expect((await tasks.getById(year.id))?.isDone, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('creates root goal from tree header and child from node sheet', (
    WidgetTester tester,
  ) async {
    final LocalTaskRepository tasks = await pump(tester);
    expect(key('mobile_tree_empty_create'), findsOneWidget);
    await tester.tap(key('mobile_tree_create'));
    await tester.pumpAndSettle();
    await tester.enterText(key('editor_title_input'), '2026 新年目标');
    await tester.tap(key('editor_save_button'));
    await tester.pumpAndSettle();

    final List<TaskItem> afterRoot = await tasks.getAllLive();
    expect(afterRoot, hasLength(1));
    final TaskItem year = afterRoot.single;
    expect(year.granularity, Granularity.year);

    await tester.tap(key('mobile_tree_edit_${year.id}'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_task_action_add_child'));
    await tester.pumpAndSettle();
    await tester.enterText(key('editor_title_input'), '十二月里程碑');
    await tester.tap(key('editor_save_button'));
    await tester.pumpAndSettle();

    final List<TaskItem> afterChild = await tasks.getAllLive();
    expect(afterChild, hasLength(2));
    final TaskItem child = afterChild.singleWhere(
      (TaskItem item) => item.id != year.id,
    );
    expect(child.parentId, year.id);
    expect(child.granularity, Granularity.month);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hovering a collapsed parent for 600ms expands it mid-drag', (
    WidgetTester tester,
  ) async {
    late TaskItem targetYear, targetMonth, day;
    final LocalTaskRepository tasks = await pump(
      tester,
      size: const Size(700, 920),
      seed: (LocalTaskRepository tasks) async {
        final TaskItem sourceYear = await tasks.createTask(
          const CreateTaskInput(
            title: '原年度',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        day = await tasks.createTask(
          CreateTaskInput(
            title: '待迁移日任务',
            granularity: Granularity.day,
            periodKey: '2026-12-02',
            parentId: sourceYear.id,
          ),
        );
        targetYear = await tasks.createTask(
          const CreateTaskInput(
            title: '目标年度',
            granularity: Granularity.year,
            periodKey: '2027',
          ),
        );
        targetMonth = await tasks.createTask(
          CreateTaskInput(
            title: '目标月份',
            granularity: Granularity.month,
            periodKey: '2027-01',
            parentId: targetYear.id,
          ),
        );
      },
    );

    await tester.tap(key('mobile_tree_toggle_${targetYear.id}'));
    await tester.pumpAndSettle();
    expect(graph(tester).collapsedIds, contains(targetYear.id));
    expect(key('mobile_tree_edit_${targetMonth.id}'), findsNothing);

    final TestGesture finger = await tester.startGesture(
      tester.getCenter(key('mobile_tree_edit_${day.id}')),
    );
    await tester.pump(const Duration(milliseconds: 360));
    expect(key('mobile_tree_drag_feedback'), findsOneWidget);

    await finger.moveTo(treePoint(tester, targetYear.id));
    await tester.pump(const Duration(milliseconds: 620));
    await tester.pump();
    expect(graph(tester).collapsedIds, isNot(contains(targetYear.id)));
    expect(key('mobile_tree_drag_feedback'), findsOneWidget);

    await finger.moveTo(treePoint(tester, targetMonth.id));
    await tester.pump();
    await finger.up();
    await tester.pumpAndSettle();
    expect((await tasks.getById(day.id))?.parentId, targetMonth.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tree mode and collapse state survive a component remount and rotation',
    (WidgetTester tester) async {
      late TaskItem year;
      await pump(
        tester,
        seed: (LocalTaskRepository tasks) async {
          year = await tasks.createTask(
            const CreateTaskInput(
              title: '年度目标',
              granularity: Granularity.year,
              periodKey: '2026',
            ),
          );
          await tasks.createTask(
            CreateTaskInput(
              title: '月度目标',
              granularity: Granularity.month,
              periodKey: '2026-12',
              parentId: year.id,
            ),
          );
        },
      );

      await tester.tap(key('mobile_tree_collapse_all'));
      await tester.pumpAndSettle();
      expect(graph(tester).collapsedIds, contains(year.id));
      expect(key('mobile_tree_expand_all'), findsOneWidget);

      await tester.tap(key('mobile_tree_mode'));
      await tester.pumpAndSettle();
      expect(key('mobile_tree_list'), findsOneWidget);

      Navigator.of(tester.element(find.byType(MobileGoalTree))).pop();
      await tester.pumpAndSettle();
      await showTreeComponent(tester, const MobileGoalTree());
      expect(key('mobile_tree_list'), findsOneWidget);
      expect(find.text('+1 子任务'), findsOneWidget);

      await tester.tap(key('mobile_tree_mode'));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(640, 360);
      await tester.pumpAndSettle();
      expect(graph(tester).collapsedIds, contains(year.id));
      expect(key('mobile_tree_canvas'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'relation bottom sheet highlights focused task and jumps to goal tree',
    (WidgetTester tester) async {
      late TaskItem year, day;
      await pump(
        tester,
        openTree: false,
        seed: (LocalTaskRepository tasks) async {
          year = await tasks.createTask(
            const CreateTaskInput(
              title: '年度愿景',
              granularity: Granularity.year,
              periodKey: '2026',
            ),
          );
          day = await tasks.createTask(
            CreateTaskInput(
              title: '今日行动',
              granularity: Granularity.day,
              periodKey: '2026-12-02',
              parentId: year.id,
            ),
          );
        },
      );

      await tester.tap(key('mobile_task_menu_${day.id}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('查看关联复盘树'));
      await tester.pumpAndSettle();

      expect(find.text('关联复盘树'), findsOneWidget);
      expect(key('mobile_tree_focused_${day.id}'), findsOneWidget);
      expect(key('mobile_relations_open_tree'), findsOneWidget);

      await tester.tap(key('mobile_relations_open_tree'));
      await tester.pumpAndSettle();
      final workspace = tester.widget<PreviewWorkspace>(find.byType(PreviewWorkspace));
      expect(workspace.workspaceController!.selected?.taskId, day.id);
      expect(find.byType(MobileGoalTree), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
