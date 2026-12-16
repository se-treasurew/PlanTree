import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/widgets/reparent_task_dialog.dart';
import 'package:plantree/presentation/widgets/task_editor_dialog.dart';

void main() {
  late LocalPlanningRepository plans;
  late LocalTaskRepository tasks;
  late TaskItem day;
  late TaskItem year;
  late TaskActionsController actions;
  final date = DateTime(2026, 12, 31);

  setUp(() async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    plans = LocalPlanningRepository(db, clock: () => date);
    tasks = LocalTaskRepository(db, clockUtc: () => date.toUtc());
    final goal = await plans.saveGoal(title: '长期研究');
    day = await tasks.createTask(
      CreateTaskInput(
        title: '验证',
        granularity: Granularity.day,
        periodKey: '2026-12-31',
        goalId: goal.id,
      ),
    );
    year = await tasks.createTask(
      const CreateTaskInput(
        title: '年度',
        granularity: Granularity.year,
        periodKey: '2026',
      ),
    );
    final scope = ProviderContainer(
      overrides: [taskRepositoryProvider.overrideWithValue(tasks)],
    );
    addTearDown(scope.dispose);
    actions = scope.read(taskActionsProvider);
  });

  test('calendar & classic tree retain direct goal identity on undo and reject stale moves', () async {
    final moved = await actions.reparentTask(day, year.id);
    expect(moved.parent, TaskParent.task(year.id));
    expect(moved.goalId, isNull);
    final restored = await actions.reparentTask(day, year.id, undo: true);
    expect(restored.parent, day.parent);
    expect(restored.periodKey, day.periodKey);
    final independent = await actions.reparentTask(restored, null);
    expect(independent.parent.isIndependent, isTrue);
    expect(const ReparentChoice(null).changes(restored), isTrue);
    expect(const ReparentChoice(null).changes(independent), isFalse);
    final goalB = await plans.saveGoal(title: '另一个长期目标');
    await plans.reparent(independent, TaskParent.goal(goalB.id));
    for (final undo in [false, true]) {
      await expectLater(
        actions.reparentTask(day, null, undo: undo),
        throwsA(isA<DomainValidationException>()),
      );
    }
    expect((await tasks.getById(day.id))!.goalId, goalB.id);
    expect((await plans.loadHistory(day.id)).events, hasLength(5));
  });

  testWidgets(
    'ordinary editor preserves the direct goal, explicit detach is identified separately',
    (t) async {
      late BuildContext host;
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.crispLight(),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                host = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      final edit = showTaskEditorDialog(
        host,
        anchorDate: date,
        today: date,
        allLiveTasks: [year, day],
        existingTask: day,
      );
      await t.pumpAndSettle();
      final parent = find.textContaining('直属长期目标');
      expect(parent, findsOneWidget);
      await t.ensureVisible(parent);
      await t.tap(parent);
      await t.pumpAndSettle();
      expect(find.text('保留原长期目标'), findsOneWidget);
      await t.tap(find.text('保留原长期目标'));
      await t.pumpAndSettle();
      Navigator.of(host).pop();
      await t.pumpAndSettle();
      expect(await edit, isNull);
      final choice = showReparentTaskDialog(
        host,
        task: day,
        allLiveTasks: [year, day],
      );
      await t.pumpAndSettle();
      await t.tap(find.text('移出长期目标，设为独立节点'));
      await t.pumpAndSettle();
      final selected = (await choice)!;
      expect(selected.parentId, isNull);
      expect(selected.changes(day), isTrue);
      expect(t.takeException(), isNull);
    },
  );
}
