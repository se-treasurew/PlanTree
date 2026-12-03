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
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';

void main() {
  Finder key(String value) => find.byKey(ValueKey<String>(value));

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
    await tester.tap(key('mobile_nav_tree'));
    await tester.pumpAndSettle();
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

  testWidgets('tree expands roots, collapses deeper levels with counts', (
    WidgetTester tester,
  ) async {
    late TaskItem year, month;
    await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        year = tree.year;
        month = tree.month;
      },
    );
    expect(find.text('年度目标'), findsOneWidget);
    expect(find.text('月度目标'), findsOneWidget);
    expect(find.text('当天计划'), findsNothing);
    expect(find.text('+1 子任务'), findsOneWidget);

    await tester.tap(key('mobile_tree_toggle_${month.id}'));
    await tester.pumpAndSettle();
    expect(find.text('当天计划'), findsOneWidget);
    expect(find.text('+1 子任务'), findsNothing);

    await tester.tap(key('mobile_tree_toggle_${month.id}'));
    await tester.pumpAndSettle();
    expect(find.text('当天计划'), findsNothing);

    await tester.tap(key('mobile_tree_toggle_${year.id}'));
    await tester.pumpAndSettle();
    expect(find.text('月度目标'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tree filters share desktop rules', (WidgetTester tester) async {
    late TaskItem month;
    await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        month = tree.month;
        await tasks.setTaskStatus(taskId: month.id, status: TaskStatus.done);
        final TaskItem archived = await tasks.createTask(
          const CreateTaskInput(
            title: '已归档目标',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        await tasks.setTaskStatus(taskId: archived.id, status: TaskStatus.done);
      },
    );
    expect(find.text('已归档目标'), findsOneWidget);

    await tester.tap(key('mobile_tree_filter'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_tree_filter_todoOnly'));
    await tester.pumpAndSettle();
    expect(find.text('已归档目标'), findsNothing);
    expect(find.text('年度目标'), findsOneWidget);
    expect(find.text('月度目标'), findsOneWidget);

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
    await tester.tap(key('mobile_tree_menu_${year.id}'));
    await tester.pumpAndSettle();
    expect(find.text('编辑任务'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(key('mobile_tree_edit_${year.id}'));
    await tester.pumpAndSettle();
    expect(key('editor_title_input'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(key('mobile_tree_status_${year.id}'));
    await tester.pumpAndSettle();
    expect((await tasks.getById(year.id))?.isDone, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('graph and list share collapse state and graph zoom resets', (
    WidgetTester tester,
  ) async {
    late TaskItem month;
    await pump(
      tester,
      seed: (LocalTaskRepository tasks) async {
        month = (await seedTree(tasks)).month;
      },
    );
    expect(key('mobile_tree_graph'), findsOneWidget);
    expect(
      find.byWidgetPredicate((Widget widget) => widget is InteractiveViewer),
      findsOneWidget,
    );

    await tester.tap(key('mobile_tree_toggle_${month.id}'));
    await tester.pumpAndSettle();
    expect(find.text('当天计划'), findsOneWidget);

    await tester.tap(key('mobile_tree_mode'));
    await tester.pumpAndSettle();
    expect(key('mobile_tree_list'), findsOneWidget);
    expect(find.text('当天计划'), findsOneWidget);

    await tester.tap(key('mobile_tree_mode'));
    await tester.pumpAndSettle();
    expect(key('mobile_tree_graph'), findsOneWidget);
    expect(find.text('当天计划'), findsOneWidget);

    await tester.tap(key('mobile_tree_zoom_in'));
    await tester.pumpAndSettle();
    InteractiveViewer viewer = tester.widget(find.byType(InteractiveViewer));
    expect(
      viewer.transformationController!.value.getMaxScaleOnAxis(),
      greaterThan(1),
    );
    await tester.tap(key('mobile_tree_graph_reset'));
    await tester.pumpAndSettle();
    viewer = tester.widget(find.byType(InteractiveViewer));
    expect(viewer.transformationController!.value.getMaxScaleOnAxis(), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deep tree fits narrow width with large text', (
    WidgetTester tester,
  ) async {
    late TaskItem year, month;
    await pump(
      tester,
      size: const Size(360, 720),
      textScale: 1.5,
      seed: (LocalTaskRepository tasks) async {
        final tree = await seedTree(tasks);
        year = tree.year;
        month = tree.month;
      },
    );
    await tester.tap(key('mobile_tree_toggle_${month.id}'));
    await tester.pumpAndSettle();
    expect(find.text('当天计划'), findsOneWidget);
    expect(find.text('年度目标'), findsOneWidget);
    expect(year.id, isNotEmpty);
    expect(tester.takeException(), isNull);
  });
}
