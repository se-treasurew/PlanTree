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
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

void main() {
  const String day = '2026-12-02';

  Future<({LocalTaskRepository tasks, LocalSettingsRepository settings})> pump(
    WidgetTester tester, {
    Future<void> Function(LocalTaskRepository, LocalSettingsRepository)? seed,
  }) async {
    tester.view.physicalSize = const Size(390, 780);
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
    final LocalSettingsRepository settings = LocalSettingsRepository(db);
    await seed?.call(tasks, settings);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(settings),
          localClockProvider.overrideWithValue(() => DateTime(2026, 12, 2)),
        ],
        child: MaterialApp(
          theme: AppTheme.crispLight(),
          home: const MobileWorkspace(platformSettings: Text('手机提醒用例')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (tasks: tasks, settings: settings);
  }

  Finder key(String value) => find.byKey(ValueKey<String>(value));

  testWidgets(
    'creates, links, completes, edits and deletes a scheduled day task',
    (WidgetTester tester) async {
      late TaskItem parent;
      final data = await pump(
        tester,
        seed: (LocalTaskRepository tasks, _) async {
          parent = await tasks.createTask(
            const CreateTaskInput(
              title: '上级目标',
              granularity: Granularity.week,
              periodKey: '2026-W49',
            ),
          );
        },
      );
      await tester.tap(key('mobile_add_task'));
      await tester.pumpAndSettle();
      await tester.enterText(key('editor_title_input'), '手机新建任务');
      await tester.ensureVisible(key('editor_parent_dropdown'));
      await tester.tap(key('editor_parent_dropdown'));
      await tester.pumpAndSettle();
      await tester.tap(key('reparent_option_${parent.id}'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('editor_enable_schedule'));
      await tester.tap(key('editor_enable_schedule'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('editor_save_button'));
      await tester.tap(key('editor_save_button'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('已排期'), findsOneWidget);
      expect(find.text('09:00–09:30'), findsOneWidget);
      final TaskItem task = (await data.tasks.getByPeriod(
        Granularity.day,
        day,
      )).single;
      expect(task.parentId, parent.id);

      await tester.tap(key('mobile_task_status_${task.id}'));
      await tester.pumpAndSettle();
      expect((await data.tasks.getById(task.id))?.isDone, isTrue);
      await tester.tap(key('mobile_task_edit_${task.id}'));
      await tester.pumpAndSettle();
      await tester.enterText(key('editor_title_input'), '手机已编辑');
      await tester.ensureVisible(key('editor_save_button'));
      await tester.tap(key('editor_save_button'));
      await tester.pumpAndSettle();
      expect(find.text('手机已编辑'), findsOneWidget);
      await tester.tap(key('mobile_task_menu_${task.id}'));
      await tester.pumpAndSettle();
      final Finder sheet = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('删除任务'),
        160,
        scrollable: sheet,
      );
      await tester.tap(find.text('删除任务'));
      await tester.pumpAndSettle();
      await tester.tap(key('confirm_delete_button'));
      await tester.pumpAndSettle();
      expect(await data.tasks.getById(task.id), isNull);
      expect(await data.tasks.getById(parent.id), isNotNull);
    },
  );

  testWidgets(
    'navigates the four scales, tree, and mobile settings at phone width',
    (WidgetTester tester) async {
      await pump(
        tester,
        seed: (LocalTaskRepository tasks, _) async {
          final TaskItem parent = await tasks.createTask(
            const CreateTaskInput(
              title: '年度目标',
              granularity: Granularity.year,
              periodKey: '2026',
            ),
          );
          await tasks.createTask(
            CreateTaskInput(
              title: '当天计划',
              granularity: Granularity.day,
              periodKey: day,
              parentId: parent.id,
            ),
          );
        },
      );
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(MobileWorkspace)),
        listen: false,
      );
      for (final AppSection section in <AppSection>[
        AppSection.week,
        AppSection.month,
        AppSection.year,
        AppSection.day,
      ]) {
        await tester.tap(key('mobile_scale_${section.name}'));
        await tester.pumpAndSettle();
        expect(container.read(shellNavigationProvider), section);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(key('mobile_next_period'));
      await tester.pumpAndSettle();
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));
      await tester.tap(key('mobile_current_period'));
      await tester.pumpAndSettle();
      expect(find.text('当天计划'), findsOneWidget);
      await tester.tap(key('mobile_nav_tree'));
      await tester.pumpAndSettle();
      expect(find.text('年度目标'), findsOneWidget);
      expect(find.text('当天计划'), findsOneWidget);
      await tester.tap(key('mobile_nav_settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('手机提醒用例'), 160);
      expect(find.text('手机提醒用例'), findsOneWidget);
      expect(find.text('桌面与后台'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('opens touch relation actions and retains hidden-view detail', (
    WidgetTester tester,
  ) async {
    late String taskId;
    await pump(
      tester,
      seed:
          (LocalTaskRepository tasks, LocalSettingsRepository settings) async {
            final TaskItem goal = await tasks.createTask(
              const CreateTaskInput(
                title: '周目标',
                granularity: Granularity.week,
                periodKey: '2026-W49',
              ),
            );
            final TaskItem task = await tasks.createTask(
              CreateTaskInput(
                title: '隐藏日任务',
                granularity: Granularity.day,
                periodKey: day,
                parentId: goal.id,
              ),
            );
            taskId = task.id;
            await settings.setViewEnabled(Granularity.day, false);
          },
    );
    expect(key('mobile_scale_day'), findsNothing);
    await tester.ensureVisible(key('mobile_period_$day'));
    await tester.tap(key('mobile_period_$day'));
    await tester.pumpAndSettle();
    await tester.tap(key('mobile_task_menu_$taskId'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看关联复盘树'));
    await tester.pumpAndSettle();
    expect(find.text('关联复盘树'), findsOneWidget);
    expect(find.textContaining('视图已隐藏'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
