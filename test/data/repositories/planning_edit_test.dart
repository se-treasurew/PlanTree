import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/local/tables/planning_capture.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_edit.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/schedule_overlap.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/planning_sync_rules.dart';

void main() {
  late AppDatabase db;
  late LocalPlanningRepository repo;
  late LocalTaskRepository calendar;
  late LongTermGoal goal;
  late TaskItem week, day;
  late DateTime now;
  Future<TaskItem> add(String date, {String? parent, int start = 600}) =>
      repo.createTask(
        CreateTaskInput(
          title: '复核',
          granularity: Granularity.day,
          periodKey: date,
          startMinute: start,
          endMinute: start + 30,
          remindOffsetMinutes: 10,
          parentId: parent,
        ),
      );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    now = DateTime(2027, 1, 4, 9);
    repo = LocalPlanningRepository(db, clock: () => now);
    calendar = LocalTaskRepository(db, clockUtc: () => now);
    goal = await repo.saveGoal(title: '论文');
    week = await repo.createTask(
      CreateTaskInput(
        title: '实验',
        granularity: Granularity.week,
        periodKey: '2026-W53',
        goalId: goal.id,
      ),
    );
    day = await add('2027-01-04', parent: week.id);
  });

  test(
    'a mixed batch is idempotent, reversible, replayable and restorable',
    () async {
      final request = PlanningEdit.period(await repo.loadCurrent(), {
        week.id: '2027-W01',
        day.id: '2027-01-06',
      }, defer: true);
      final action = (await repo.applyEdit(request))!;
      expect(await repo.applyEdit(request), isNull);
      expect(action.changes, hasLength(2));
      expect(
        (await repo.load()).events.where((e) => e.operationId == request.id),
        hasLength(2),
      );
      final undo = (await repo.reverse(action))!;
      expect(await repo.reverse(action), isNull);
      expect(
        (await repo.loadCurrent()).tasks[week.id]!.periodKey,
        week.periodKey,
      );
      final redo = (await repo.reverse(undo))!;
      final fresh = await repo.load();
      expect(fresh.tasks[day.id]!.deferCount, 1);
      expect(fresh.tasks[day.id]!.parentId, week.id);
      expect(fresh.tasks[day.id]!.originalPeriodKey, day.periodKey);
      expect(
        fresh.events
            .where((e) => e.operationId == redo.operationId)
            .map((e) => e.action),
        ['defer', 'defer'],
      );
      final backup = await repo.exportBackup();
      final second = AppDatabase(NativeDatabase.memory());
      addTearDown(second.close);
      final other = LocalPlanningRepository(second);
      await other.restore(backup);
      expect(await other.exportBackup(), backup);
      await repo.reverse(redo);
      expect((await repo.loadCurrent()).tasks[day.id]!.deferCount, 0);
    },
  );

  test('conflict found on second row or aborted insert leaves the whole batch untouched', () async {
    await add('2027-01-10');
    final data = await repo.load();
    final edit = PlanningEdit.period(data, {
      week.id: '2027-W01',
      day.id: '2027-01-10',
    });
    late ScheduleOverlapApproval decision;
    try {
      await repo.applyEdit(edit);
      fail('Expected confirmation');
    } on ScheduleOverlapException catch (e) {
      decision = e.approval;
    }
    expect((await repo.load()).tasks, data.tasks);
    expect(await db.select(db.planningBatches).get(), isEmpty);
    await db.customStatement(
      """CREATE TRIGGER stop_second BEFORE INSERT ON plan_events
      WHEN NEW.to_period='2027-01-10' BEGIN SELECT RAISE(ABORT,'test rollback'); END""",
    );
    await expectLater(
      repo.applyEdit(edit, approvals: [decision]),
      throwsA(
        predicate<Object>(
          (error) => error.toString().contains('test rollback'),
        ),
      ),
    );
    expect((await repo.load()).tasks, data.tasks);
    expect((await repo.load()).events, hasLength(data.events.length));
    expect(await db.select(db.planningBatches).get(), isEmpty);
    await db.customStatement('DROP TRIGGER stop_second');
    await repo.applyEdit(edit, approvals: [decision]);
    expect((await repo.load()).tasks[week.id]!.periodKey, '2027-W01');
  });

  test(
    'previews and inverse receipts guard selected rows, descendants and target',
    () async {
      final target = await repo.saveGoal(title: '新目标');
      final edit = PlanningEdit.move(await repo.loadCurrent(), [
        week.id,
        day.id,
      ], TaskParent.goal(target.id));
      await repo.saveGoal(previous: target, title: '另一窗口改名');
      await expectLater(
        repo.applyEdit(edit),
        throwsA(isA<DomainValidationException>()),
      );
      final receipt = (await repo.applyEdit(
        PlanningEdit.move(await repo.loadCurrent(), [
          week.id,
          day.id,
        ], TaskParent.goal(target.id)),
      ))!;
      expect(receipt.changes.single.after.id, week.id);
      await calendar.updateTask(
        UpdateTaskInput(taskId: day.id, title: '另一端编辑'),
      );
      await expectLater(
        repo.reverse(receipt),
        throwsA(isA<DomainValidationException>()),
      );
      expect((await repo.loadCurrent()).tasks[week.id]!.goalId, target.id);
      expect((await repo.loadCurrent()).tasks[day.id]!.title, '另一端编辑');
    },
  );

  test(
    'sort, undo and redo preserve event heads, reminders and unrelated rows',
    () async {
      final second = await add(day.periodKey, start: 680);
      final before = await repo.load();
      final edit = PlanningEdit.sort(before, [day.id], OrderMove.last);
      expect(
        await calendar.markNotifiedIfScheduleMatches(
          taskId: day.id,
          expectedPeriodKey: day.periodKey,
          expectedStartMinute: 600,
          expectedRemindOffsetMinutes: 10,
          notifiedAtUtc: now.toUtc(),
        ),
        isTrue,
      );
      final moved = (await repo.applyEdit(edit))!;
      expect(
        moved.changes.single.after.sortOrder,
        greaterThan(second.sortOrder),
      );
      final undo = (await repo.reverse(moved))!;
      expect(
        (await repo.loadCurrent()).tasks[day.id]!.sortOrder,
        day.sortOrder,
      );
      final redo = (await repo.reverse(undo))!;
      final after = await repo.load();
      expect(after.tasks[day.id]!.planRevisionId, day.planRevisionId);
      expect(after.events.length, before.events.length);
      expect(after.tasks[day.id]!.notifiedAtUtcMs, now.millisecondsSinceEpoch);
      expect(after.tasks[second.id], second);
      await add(day.periodKey, start: 750);
      await expectLater(
        repo.reverse(redo),
        throwsA(isA<DomainValidationException>()),
      );
    },
  );

  test(
    'task and goal inline edits preserve contents through repeated inversion',
    () async {
      final changed = (await repo.applyEdit(
        PlanningEdit.rename(await repo.loadCurrent(), day.id, ' 新标题 '),
      ))!;
      expect(changed.changes.single.after.title, '新标题');
      final inverse = (await repo.reverse(changed))!;
      expect((await repo.loadCurrent()).tasks[day.id]!.title, day.title);
      await repo.reverse(inverse);
      final rename = await repo.editGoal(goal, (
        title: '长期研究',
        note: '研究记录',
        color: TaskColor.blue,
      ));
      final reverted = (await repo.reverse(rename))!;
      expect((await repo.loadCurrent()).goals[goal.id]!.title, goal.title);
      await repo.reverse(reverted);
      final result = await repo.load();
      expect(result.tasks[day.id]!.title, '新标题');
      expect(result.goals[goal.id]!.title, '长期研究');
      expect(result.goals[goal.id]!.note, '研究记录');
      expect(result.goals[goal.id]!.color, TaskColor.blue);
      expect(result.tasks[day.id]!.startMinute, 600);
    },
  );
  test('an oversized online batch cannot poison the local outbox', () async {
    final extra = await add(day.periodKey, start: 660);
    // Two individually encodable notes become one over-limit wire operation.
    await db.customStatement('UPDATE tasks SET note=? WHERE id IN (?, ?)', [
      'x' * (PlanningSyncRules.maxRequestBytes ~/ 2),
      day.id,
      extra.id,
    ]);
    await db.customStatement(
      "INSERT INTO sync_meta (key,value) VALUES('account_id','test'),('planning_protocol','2')",
    );
    await installPlanningCapture(db);
    final snapshot = await repo.loadCurrent();
    final request = PlanningEdit.move(snapshot, [
      day.id,
      extra.id,
    ], TaskParent.goal(goal.id));
    await expectLater(
      repo.applyEdit(request),
      throwsA(
        isA<DomainValidationException>().having(
          (e) => e.message,
          'reason',
          contains('同步上限'),
        ),
      ),
    );
    expect((await repo.loadCurrent()).tasks[day.id]!.parentId, week.id);
    expect((await repo.loadCurrent()).tasks[extra.id]!.goalId, isNull);
    expect(await db.select(db.planningBatches).get(), isEmpty);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    expect(
      await db
          .customSelect(
            "SELECT 1 FROM sync_meta WHERE key='planning_operation'",
          )
          .get(),
      isEmpty,
    );
  });

  test(
    'a single oversized note rolls back its task, revision and queue',
    () async {
      await db.customStatement(
        "INSERT INTO sync_meta (key,value) VALUES('account_id','test'),('planning_protocol','2')",
      );
      await installPlanningCapture(db);
      final snapshot = await repo.load();
      final request = PlanningEdit.content(snapshot, day.id, (
        title: '新标题',
        note: '多' * (PlanningSyncRules.maxRequestBytes ~/ 3),
        color: null,
      ));
      await expectLater(
        repo.applyEdit(request),
        throwsA(
          isA<DomainValidationException>().having(
            (e) => e.message,
            'reason',
            contains('单项内容超过同步上限'),
          ),
        ),
      );
      final after = await repo.load();
      expect(after.tasks, snapshot.tasks);
      expect(after.events, hasLength(snapshot.events.length));
      expect(await db.select(db.planningBatches).get(), isEmpty);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'undo protects the whole operation even if only the second task is stale',
    () async {
      final other = await add(day.periodKey, start: 680);
      final data = await repo.loadCurrent();
      final moved = (await repo.applyEdit(
        PlanningEdit.move(data, [day.id, other.id], TaskParent.goal(goal.id)),
      ))!;
      await calendar.updateTask(
        UpdateTaskInput(taskId: other.id, title: '远端修改'),
      );
      await expectLater(
        repo.reverse(moved),
        throwsA(isA<DomainValidationException>()),
      );
      final result = await repo.loadCurrent();
      expect(result.tasks[day.id]!.goalId, goal.id);
      expect(result.tasks[other.id]!.title, '远端修改');
      expect(await db.select(db.planningBatches).get(), hasLength(1));
    },
  );

  test(
    'do not undo a goal edited on another device in the same millisecond',
    () async {
      final result = await repo.editGoal(goal, (
        title: '本机修改',
        note: null,
        color: null,
      ));
      await db.customStatement(
        'UPDATE long_term_goals SET title=? WHERE id=?',
        ['并发改名', goal.id],
      );
      await expectLater(
        repo.reverse(result),
        throwsA(isA<DomainValidationException>()),
      );
      expect((await repo.loadCurrent()).goals[goal.id]!.title, '并发改名');
    },
  );

  test(
    'an intervening insertion cannot take the same destination weight',
    () async {
      final edit = PlanningEdit.period(await repo.loadCurrent(), {
        day.id: '2027-01-07',
      });
      final inserted = await add('2027-01-07', start: 720);
      final result = (await repo.applyEdit(edit))!;
      expect(
        result.changes.single.after.sortOrder,
        greaterThan(inserted.sortOrder),
      );
      await repo.reverse(result);
      expect((await repo.loadCurrent()).tasks[inserted.id], inserted);
    },
  );
}
