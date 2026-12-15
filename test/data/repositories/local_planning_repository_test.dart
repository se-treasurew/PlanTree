import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/schedule_overlap.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/planning_repository.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/planning_trial.dart';

const _week = CreateTaskInput(
  title: '报销',
  granularity: Granularity.week,
  periodKey: '2026-W53',
);

CreateTaskInput _day({String? goal, String? parent}) => CreateTaskInput(
  title: '复核',
  granularity: Granularity.day,
  periodKey: '2027-01-03',
  parentId: parent,
  goalId: goal,
  startMinute: 480,
  endMinute: 510,
  remindOffsetMinutes: 15,
  color: TaskColor.orange,
);

Future<TaskItem> _createOverlapping(
  LocalPlanningRepository repo,
  CreateTaskInput input,
) async {
  try {
    await repo.createTask(input);
    fail('A repeated interval should require approval');
  } on ScheduleOverlapException catch (e) {
    return repo.createTask(input, approval: e.approval);
  }
}

void main() {
  late AppDatabase db;
  late LocalPlanningRepository repo;
  late File file;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp(
      'plantree_planning_test_',
    );
    addTearDown(() => dir.delete(recursive: true));
    file = File('${dir.path}/test.sqlite');
    db = AppDatabase(NativeDatabase(file));
    repo = LocalPlanningRepository(db, clock: () => DateTime.utc(2026, 12, 15));
    addTearDown(() => db.close());
  });

  test('restart keeps standalone work, attribution and completion without a progress roll-up', () async {
    expect((await repo.load()).canRestore, isTrue);
    final goal = await repo.saveGoal(
      title: '  长期目标  ',
      note: '说明',
      color: TaskColor.blue,
    );
    expect(goal.id[14], '7');
    expect(goal.title, '长期目标');
    final week = await repo.createTask(_week);
    final day = await repo.createTask(_day(parent: week.id));
    await repo.reparent(week, TaskParent.goal(goal.id));
    await repo.changeStatus(day, TaskStatus.done);
    await db.close();
    db = AppDatabase(NativeDatabase(file));
    repo = LocalPlanningRepository(db);
    final data = await repo.load();
    expect(data.canRestore, isFalse);
    expect(data.isLocal, isTrue);
    expect(data.goals[goal.id]!.note, '说明');
    expect(data.goals[goal.id]!.color, TaskColor.blue);
    expect(data.goals[goal.id]!.isDone, isFalse);
    expect(data.tasks[day.id]!.isDone, isTrue);
    expect(data.tasks[week.id]!.isTodo, isTrue);
    expect(data.tasks[week.id]!.goalId, goal.id);
    expect(data.tasks[day.id]!.goalId, isNull);
    expect(data.pathFor(data.tasks[day.id]!), ['长期目标', '报销']);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    expect(
      () => PlanningTrial.addGoal(data, '意外修改'),
      throwsA(isA<DomainException>()),
    );
  });

  test(
    'direct and inherited attribution are exclusive and preserve scheduling',
    () async {
      final goal = await repo.saveGoal(title: '项目');
      final week = await repo.createTask(_week);
      final task = await repo.createTask(_day(goal: goal.id));
      await db.customStatement('UPDATE tasks SET notified_at=123 WHERE id=?', [
        task.id,
      ]);
      await repo.reparent(task, TaskParent.task(week.id));
      final moved = (await repo.load()).tasks[task.id]!;
      expect(moved.goalId, isNull);
      expect(moved.parentId, week.id);
      expect(moved.notifiedAtUtcMs, 123);
      expect(moved.hasSameSchedulingState(task), isTrue);
      expect(moved.originalPeriodKey, task.originalPeriodKey);
      await expectLater(
        repo.reparent(task, const TaskParent.independent()),
        throwsA(isA<DomainValidationException>()),
      );
      await expectLater(
        repo.reparent(week, TaskParent.task(task.id)),
        throwsA(isA<InvalidParentRelationException>()),
      );
      await expectLater(
        repo.createTask(_day(parent: week.id, goal: goal.id)),
        throwsA(isA<InvalidParentRelationException>()),
      );
      await expectLater(
        db.customStatement('UPDATE tasks SET goal_id=? WHERE id=?', [
          goal.id,
          task.id,
        ]),
        throwsA(anything),
      );
      await repo.reparent(moved, const TaskParent.independent());
      final detached = (await repo.load()).tasks[task.id]!;
      expect(detached.parent.isIndependent, isTrue);
      expect(detached.remindOffsetMinutes, 15);
      await repo.reparent(detached, TaskParent.goal(goal.id));
      await repo.editTask(
        detached,
        title: '更名',
        note: '备注',
        color: TaskColor.green,
      );
      final edited = (await repo.load()).tasks[task.id]!;
      expect(edited.goalId, goal.id);
      expect(edited.color, TaskColor.green);
      await expectLater(
        repo.editTask(detached, title: '旧草稿'),
        throwsA(isA<DomainValidationException>()),
      );
      final copy = await LocalTaskRepository(
        db,
      ).copyTaskToPeriod(sourceTaskId: task.id, targetPeriodKey: '2027-01-05');
      expect(copy.goalId, goal.id);
      expect(copy.planRevisionId, isNotNull);
      expect(copy.planRevisionId, isNot(edited.planRevisionId));
      expect(
        (await repo.load()).events
            .singleWhere((e) => e.taskId == copy.id)
            .previousId,
        isNull,
      );
      expect(copy.notifiedAtUtcMs, isNull);
    },
  );

  test('archive preserves children, stale edits fail and restore accepts new tasks', () async {
    var goal = await repo.saveGoal(title: 'A');
    final task = await repo.createTask(_day(goal: goal.id));
    final edited = await repo.saveGoal(previous: goal, title: 'B');
    await expectLater(
      repo.changeGoal(goal, GoalAction.delete),
      throwsA(isA<DomainException>()),
    );
    await repo.changeGoal(edited, GoalAction.complete);
    goal = (await repo.load()).goals.values.single;
    expect(goal.isDone, isTrue);
    await repo.changeGoal(goal, GoalAction.archive);
    final data = await repo.load();
    expect(data.tasks[task.id]!.isTodo, isTrue);
    expect(data.pathFor(task), ['B']);
    goal = data.goals.values.single;
    expect(goal.isArchived, isTrue);
    expect(goal.isDone, isTrue);
    await expectLater(
      repo.createTask(_day(goal: goal.id)),
      throwsA(isA<InvalidParentRelationException>()),
    );
    await repo.changeGoal(goal, GoalAction.unarchive);
    goal = (await repo.load()).goals.values.single;
    await repo.changeGoal(goal, GoalAction.reopen);
    expect((await repo.load()).goals.values.single.completedAtUtcMs, isNull);
    expect(
      (await _createOverlapping(repo, _day(goal: goal.id))).goalId,
      goal.id,
    );
  });

  test('failure during deletion restores the whole branch, then only direct work detaches', () async {
    final goal = await repo.saveGoal(title: 'A');
    final week = await repo.createTask(_week);
    await repo.reparent(week, TaskParent.goal(goal.id));
    final day = await repo.createTask(_day(parent: week.id));
    final old = await _createOverlapping(repo, _day(goal: goal.id));
    await repo.deleteTask(old);
    await db.customStatement(
      '''CREATE TRIGGER fail_goal BEFORE UPDATE OF deleted_at
        ON long_term_goals BEGIN SELECT RAISE(ABORT,'fail'); END''',
    );
    await expectLater(
      repo.changeGoal(goal, GoalAction.delete),
      throwsA(anything),
    );
    expect((await repo.load()).pathFor(day), ['A', '报销']);
    await db.customStatement('DROP TRIGGER fail_goal');
    await repo.changeGoal(goal, GoalAction.delete);
    final data = await repo.load();
    expect(data.goals, isEmpty);
    expect(data.tasks[week.id]!.parent.isIndependent, isTrue);
    expect(data.pathFor(day), ['报销']);
    expect(
      (await LocalTaskRepository(
        db,
      ).getById(old.id, includeDeleted: true))!.goalId,
      goal.id,
    );
    await expectLater(
      repo.reparent(week, TaskParent.goal(goal.id)),
      throwsA(isA<DomainException>()),
    );
    await repo.deleteTask(data.tasks[week.id]!);
    expect((await repo.load()).tasks[day.id]!.parent.isIndependent, isTrue);
  });

  test('a planning library, account A and account B cannot be mixed', () async {
    final task = await repo.createTask(_week);
    await expectLater(
      DriftSyncBackend(db).initializeAccount('user-a'),
      throwsStateError,
    );
    await expectLater(
      LocalTaskRepository(db).exportBackupPayload(),
      throwsA(isA<BackupValidationException>()),
    );
    final backup = await repo.exportBackup();
    for (final id in ['user-a', 'user-b']) {
      final account = AppDatabase(NativeDatabase.memory());
      try {
        await DriftSyncBackend(account).initializeAccount(id);
        final online = LocalPlanningRepository(account);
        for (final operation in [
          () async => online.load(),
          () async => online.saveGoal(title: 'A'),
          () async => online.createTask(_week),
          () async => online.restore(backup),
          () async => online.exportBackup(),
        ]) {
          await expectLater(operation(), throwsA(isA<DomainException>()));
        }
        expect(await account.select(account.tasks).get(), isEmpty);
        expect(await account.select(account.syncOutbox).get(), isEmpty);
        expect((await account.select(account.syncMeta).getSingle()).value, id);
      } finally {
        await account.close();
      }
    }
    expect((await repo.load()).tasks.values.single, task);
  });

  test(
    'format 2 round trip keeps soft deletes and excludes local delivery state',
    () async {
      final goal = await repo.saveGoal(title: '里程碑', color: TaskColor.blue);
      final week = await repo.createTask(_week);
      await repo.reparent(week, TaskParent.goal(goal.id));
      final task = await repo.createTask(_day(parent: week.id));
      await db.customStatement('UPDATE tasks SET notified_at=123 WHERE id=?', [
        task.id,
      ]);
      final old = await _createOverlapping(repo, _day(goal: goal.id));
      await repo.deleteTask(old);
      final unused = await repo.saveGoal(title: '旧目标');
      await repo.changeGoal(unused, GoalAction.delete);
      final payload = await repo.exportBackup();
      expect(payload['format_version'], 2);
      expect(jsonEncode(payload), isNot(contains('notified_at')));
      expect(jsonEncode(payload), isNot(contains('planning_local')));
      expect(
        PlanningTrial.readBackup(
          jsonEncode(payload),
          DateTime.now(),
        ).pathFor(task),
        ['里程碑', '报销'],
      );
      await db.close();
      db = AppDatabase(NativeDatabase.memory());
      repo = LocalPlanningRepository(db);
      final reversed = {
        ...payload,
        'tasks': (payload['tasks'] as List<Object?>).reversed.toList(),
      };
      await db.customStatement(
        '''CREATE TRIGGER fail_task BEFORE INSERT ON tasks
        WHEN NEW.parent_id IS NOT NULL BEGIN SELECT RAISE(ABORT,'injected'); END''',
      );
      await expectLater(repo.restore(reversed), throwsA(anything));
      expect(await db.select(db.longTermGoals).get(), isEmpty);
      expect(await db.select(db.tasks).get(), isEmpty);
      expect(await db.select(db.syncMeta).get(), isEmpty);
      await db.customStatement('DROP TRIGGER fail_task');
      expect(await repo.restore(reversed), 3);
      expect(await repo.exportBackup(), equals(payload));
      expect((await repo.load()).tasks[task.id]!.notifiedAtUtcMs, isNull);
      await expectLater(
        repo.restore(payload),
        throwsA(isA<RestoreNotAllowedException>()),
      );
    },
  );

  test(
    'soft-deleted goals still prevent restoring over a seemingly empty library',
    () async {
      final goal = await repo.saveGoal(title: 'A');
      await repo.changeGoal(goal, GoalAction.delete);
      expect((await repo.load()).canRestore, isFalse);
      await expectLater(
        repo.restore({'format_version': 1, 'tasks': <Object?>[]}),
        throwsA(isA<RestoreNotAllowedException>()),
      );
    },
  );
}
