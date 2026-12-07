import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/widgets/task_workflow_helper.dart';

Finder _key(String name) => find.byKey(ValueKey<String>(name));

Future<({LocalTaskRepository repository, TaskItem task, TaskItem otherParent})>
_openEditor(
  WidgetTester tester, {
  required bool fullScreen,
  bool loadParents = true,
  TaskColor? color,
}) async {
  final AppDatabase database = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await database.close();
  });
  final LocalTaskRepository repository = LocalTaskRepository(database);
  final TaskItem parent = await repository.createTask(
    const CreateTaskInput(
      title: '原父任务',
      granularity: Granularity.year,
      periodKey: '2026',
    ),
  );
  final TaskItem otherParent = await repository.createTask(
    const CreateTaskInput(
      title: '新父任务',
      granularity: Granularity.year,
      periodKey: '2026',
    ),
  );
  final TaskItem task = await repository.createTask(
    CreateTaskInput(
      title: '原任务',
      note: '  原备注  ',
      granularity: Granularity.day,
      periodKey: '2026-11-30',
      parentId: parent.id,
      startMinute: 540,
      endMinute: 570,
      remindOffsetMinutes: 10,
      color: color,
    ),
  );
  final DateTime today = DateTime(2026, 11, 30);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        taskRepositoryProvider.overrideWithValue(repository),
        if (!loadParents)
          allLiveTasksProvider.overrideWith((_) => Stream.value(<TaskItem>[])),
      ],
      child: MaterialApp(
        theme: AppTheme.crispLight(),
        home: Scaffold(
          body: Consumer(
            builder: (BuildContext context, WidgetRef ref, Widget? child) {
              ref.watch(allLiveTasksProvider);
              return TextButton(
                key: const ValueKey<String>('open_test_editor'),
                onPressed: () => TaskWorkflowHelper(
                  context: context,
                  ref: ref,
                  anchorDate: today,
                  today: today,
                  fullScreenEditor: fullScreen,
                ).openEditDialog(task),
                child: const Text('打开'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(_key('open_test_editor'));
  await tester.pumpAndSettle();
  return (repository: repository, task: task, otherParent: otherParent);
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(_key('editor_save_button'));
  await tester.tap(_key('editor_save_button'));
  await tester.pumpAndSettle();
}

void main() {
  for (final bool fullScreen in <bool>[false, true]) {
    final String mode = fullScreen ? 'full-screen' : 'dialog';
    testWidgets(
      '$mode clears the selected color without changing the schedule',
      (WidgetTester tester) async {
        final env = await _openEditor(
          tester,
          fullScreen: fullScreen,
          color: TaskColor.blue,
        );
        final Finder picker = _key('editor_color_picker');
        await tester.ensureVisible(picker);
        expect(tester.widget<DropdownButton<String>>(picker).value, 'blue');
        await tester.tap(picker);
        await tester.pumpAndSettle();
        await tester.tap(find.text('无颜色').last);
        await tester.pumpAndSettle();
        await _save(tester);

        final TaskItem result = (await env.repository.getById(env.task.id))!;
        expect(result.color, isNull);
        expect(result.hasSameSchedulingState(env.task), isTrue);
        expect(result.sortOrder, env.task.sortOrder);
      },
    );

    testWidgets('$mode keeps the draft when overlap confirmation is canceled', (
      WidgetTester tester,
    ) async {
      final env = await _openEditor(tester, fullScreen: fullScreen);
      await env.repository.createTask(
        const CreateTaskInput(
          title: '已有约会',
          granularity: Granularity.day,
          periodKey: '2026-11-30',
          startMinute: 580,
          endMinute: 620,
        ),
      );
      final Finder endInput = _key('editor_结束_input');
      await tester.ensureVisible(endInput);
      await tester.enterText(endInput, '09:49');
      await _save(tester);
      expect(find.text('日程重叠'), findsOneWidget);
      expect(find.text('已有约会'), findsOneWidget);
      expect(find.text('09:40–10:20'), findsOneWidget);
      await tester.tap(_key('schedule_overlap_cancel'));
      await tester.pumpAndSettle();
      expect(endInput, findsOneWidget);
      expect(find.text('09:49'), findsOneWidget);
      expect((await env.repository.getById(env.task.id))!.endMinute, 570);

      await _save(tester);
      await tester.tap(_key('schedule_overlap_save'));
      await tester.pumpAndSettle();
      expect(endInput, findsNothing);
      expect((await env.repository.getById(env.task.id))!.endMinute, 589);
      expect(await env.repository.getAllLive(), hasLength(4));
    });

    testWidgets('$mode title-only edit preserves concurrent updates', (
      WidgetTester tester,
    ) async {
      final env = await _openEditor(tester, fullScreen: fullScreen);
      await env.repository.updateTask(
        UpdateTaskInput(
          taskId: env.task.id,
          note: '同步备注',
          parentId: env.otherParent.id,
          periodKey: '2026-12-01',
          startMinute: 600,
          endMinute: 645,
          remindOffsetMinutes: 30,
          color: TaskColor.purple,
        ),
      );
      await env.repository.setTaskStatus(
        taskId: env.task.id,
        status: TaskStatus.done,
      );
      await tester.pumpAndSettle();
      await tester.enterText(_key('editor_title_input'), '新标题');
      await _save(tester);

      final TaskItem result = (await env.repository.getById(env.task.id))!;
      expect(result.title, '新标题');
      expect(result.note, '同步备注');
      expect(result.parentId, env.otherParent.id);
      expect(result.periodKey, '2026-12-01');
      expect(result.startMinute, 600);
      expect(result.endMinute, 645);
      expect(result.remindOffsetMinutes, 30);
      expect(result.color, TaskColor.purple);
      expect(result.status, TaskStatus.done);
    });

    testWidgets('$mode refuses to clear a concurrently updated schedule', (
      WidgetTester tester,
    ) async {
      final env = await _openEditor(tester, fullScreen: fullScreen);
      final Finder clear = _key('editor_clear_schedule');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await env.repository.updateTask(
        UpdateTaskInput(taskId: env.task.id, startMinute: 555, endMinute: 600),
      );
      await _save(tester);

      final TaskItem result = (await env.repository.getById(env.task.id))!;
      expect(result.startMinute, 555);
      expect(result.endMinute, 600);
      expect(find.textContaining('任务排期或状态已变化'), findsOneWidget);
    });
  }

  testWidgets('a newly synced overlap still needs confirmation', (
    WidgetTester tester,
  ) async {
    final env = await _openEditor(tester, fullScreen: false);
    await env.repository.createTask(
      const CreateTaskInput(
        title: '首先展示的排期',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 580,
        endMinute: 595,
      ),
    );
    await tester.enterText(_key('editor_结束_input'), '10:30');
    await _save(tester);
    expect(find.text('首先展示的排期'), findsOneWidget);
    await env.repository.createTask(
      const CreateTaskInput(
        title: '确认期间出现的排期',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 600,
        endMinute: 615,
      ),
    );
    await tester.tap(_key('schedule_overlap_save'));
    await tester.pumpAndSettle();
    expect(find.text('确认期间出现的排期'), findsOneWidget);
    expect((await env.repository.getById(env.task.id))!.endMinute, 570);
    await tester.tap(_key('schedule_overlap_save'));
    await tester.pumpAndSettle();
    expect((await env.repository.getById(env.task.id))!.endMinute, 630);
  });

  testWidgets('editing a title preserves a parent absent from the chooser', (
    WidgetTester tester,
  ) async {
    final env = await _openEditor(
      tester,
      fullScreen: false,
      loadParents: false,
    );
    await tester.enterText(_key('editor_title_input'), '新标题');
    await _save(tester);

    final TaskItem result = (await env.repository.getById(env.task.id))!;
    expect(result.title, '新标题');
    expect(result.parentId, env.task.parentId);
    expect(result.note, env.task.note);
  });

  testWidgets('changing the day rejects a concurrently updated schedule', (
    WidgetTester tester,
  ) async {
    final env = await _openEditor(tester, fullScreen: false);
    await tester.tap(_key('editor_period_picker'));
    await tester.pumpAndSettle();
    await tester.tap(_key('mini_cal_day_2026-11-29'));
    await tester.pumpAndSettle();
    await env.repository.updateTask(
      UpdateTaskInput(taskId: env.task.id, startMinute: 555, endMinute: 600),
    );
    await _save(tester);

    final TaskItem result = (await env.repository.getById(env.task.id))!;
    expect(result.periodKey, env.task.periodKey);
    expect(result.startMinute, 555);
    expect(find.textContaining('任务排期或状态已变化'), findsOneWidget);
  });
}
