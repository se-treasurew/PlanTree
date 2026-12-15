import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/plan_batch.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/schedule_overlap.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/planning_branch_service.dart';
import 'package:plantree/domain/services/planning_projection_service.dart';
import 'package:plantree/domain/services/planning_trial.dart';

void main() {
  late AppDatabase db;
  late LocalPlanningRepository repo;
  late LocalTaskRepository calendar;
  late LongTermGoal goal;
  late TaskItem week, day;
  late DateTime now;
  late TaskParent root;
  const branches = PlanningBranchService();
  const projection = PlanningProjectionService();

  Future<PlanBatch> plan(
    TaskParent parent,
    PlanAction action, {
    String? period,
    Map<String, ChildDecision> children = const {},
  }) async => PlanBatch(
    impact: branches.inspect(await repo.load(), parent),
    action: action,
    period: period,
    children: children,
  );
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
    root = TaskParent.goal(goal.id);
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

  test('default completion leaves children actionable and reminders active, reopen does not cascade', () async {
    await repo.apply(await plan(root, PlanAction.complete));
    var data = await repo.load();
    expect(data.goals[goal.id]!.isDone, isTrue);
    expect(data.tasks[day.id], day);
    expect(data.tasks[week.id], week);
    expect(
      (await calendar.getPendingReminderCandidates(now)).single.id,
      day.id,
    );
    await repo.apply(
      await plan(
        TaskParent.task(week.id),
        PlanAction.cancel,
        children: {day.id: const ChildDecision.cancel()},
      ),
    );
    await repo.apply(await plan(root, PlanAction.reopen));
    await repo.apply(await plan(TaskParent.task(week.id), PlanAction.reopen));
    data = await repo.load();
    expect(data.tasks[week.id]!.isTodo, isTrue);
    expect(data.tasks[day.id]!.isCancelled, isTrue);
    expect(await calendar.getPendingReminderCandidates(now), isEmpty);
  });

  test('a batch is idempotent across repository recreation and undo is compensating', () async {
    final batch = await plan(
      root,
      PlanAction.complete,
      children: {
        week.id: const ChildDecision.complete(),
        day.id: const ChildDecision.cancel(),
      },
    );
    final receipt = (await repo.apply(batch))!;
    expect(await LocalPlanningRepository(db).apply(batch), isNull);
    var data = await repo.load();
    expect(data.tasks[week.id]!.completedAtUtcMs, now.millisecondsSinceEpoch);
    expect(data.tasks[day.id]!.isCancelled, isTrue);
    expect(
      data.events.where((e) => e.operationId == batch.id).map((e) => e.action),
      unorderedEquals(['catch_up', 'cancel']),
    );
    await repo.undo(receipt);
    await repo.undo(receipt);
    data = await repo.load();
    expect(data.tasks.values.every((t) => t.isTodo), isTrue);
    expect(data.goals.values.single.isDone, isFalse);
    expect(data.events.where((e) => e.action == 'undo'), hasLength(2));
    expect((await db.select(db.planningBatches).get()), hasLength(2));
    expect(data.tasks[day.id]!.planRevisionId, isNot(day.planRevisionId));
    expect(data.history, isEmpty);
    expect((await db.select(db.syncOutbox).get()), isEmpty);
  });

  test('inheritance is dynamic, prevents attaching into archived branches and keeps explicit child archives', () async {
    await repo.apply(await plan(root, PlanAction.archive));
    var data = await repo.load();
    expect(data.archiveSource(day), goal.title);
    expect(data.tasks[week.id], week);
    expect(data.tasks[day.id], day);
    expect(projection.time(data, now)['task:${day.id}'], isNotNull);
    expect(
      (await calendar.getPendingReminderCandidates(now)).single.id,
      day.id,
    );
    await expectLater(
      add('2027-01-05', parent: week.id),
      throwsA(isA<InvalidParentRelationException>()),
    );
    final independent = await add('2027-01-06');
    await expectLater(
      repo.reparent(independent, TaskParent.task(week.id)),
      throwsA(isA<InvalidParentRelationException>()),
    );
    await repo.reparent(week, const TaskParent.independent());
    data = await repo.load();
    expect(data.archiveSource(day), isNull);
    await repo.apply(await plan(TaskParent.task(day.id), PlanAction.archive));
    await repo.apply(await plan(TaskParent.task(week.id), PlanAction.archive));
    await repo.apply(
      await plan(TaskParent.task(week.id), PlanAction.unarchive),
    );
    data = await repo.load();
    expect(data.tasks[day.id]!.isArchived, isTrue);
    expect(data.tasks[week.id]!.isArchived, isFalse);
    expect((await calendar.getPendingReminderCandidates(now)).length, 2);
    final restored = PlanningTrial.readBackup(
      jsonEncode(await repo.exportBackup()),
      now,
    );
    expect(restored.tasks[day.id]!.isArchived, isTrue);
    expect(restored.events.where((e) => e.action == 'archive'), hasLength(2));
  });

  test('archive and detach moves one intact branch and undo restores the goal in a single unit', () async {
    final batch = await plan(
      root,
      PlanAction.archive,
      children: {week.id: const ChildDecision.move(TaskParent.independent())},
    );
    final receipt = (await repo.apply(batch))!;
    final moved = await repo.load();
    expect(moved.goals[goal.id]!.isArchived, isTrue);
    expect(moved.tasks[week.id]!.parent.isIndependent, isTrue);
    expect(moved.tasks[day.id], day);
    expect(moved.pathFor(day), ['实验']);
    expect(
      moved.events.singleWhere((e) => e.operationId == batch.id).parentPath,
      ['论文'],
    );
    await repo.undo(receipt);
    final restored = await repo.load();
    expect(restored.pathFor(day), ['论文', '实验']);
    expect(restored.goals[goal.id]!.isArchived, isFalse);
  });

  test('a failed append rolls back prior status updates, root, receipt and every event', () async {
    final before = await repo.exportBackup();
    await db.customStatement(
      """CREATE TRIGGER stop_event BEFORE INSERT ON plan_events
      WHEN NEW.action='cancel' BEGIN SELECT RAISE(ABORT,'test rollback'); END""",
    );
    final batch = await plan(
      root,
      PlanAction.complete,
      children: {
        week.id: const ChildDecision.complete(),
        day.id: const ChildDecision.cancel(),
      },
    );
    await expectLater(repo.apply(batch), throwsA(anything));
    expect(await repo.exportBackup(), before);
    expect(await db.select(db.planningBatches).get(), isEmpty);
    await db.customStatement('DROP TRIGGER stop_event');
    expect(await repo.apply(batch), isNotNull);
  });

  test('new descendants reject stale confirmations, edits after applying reject the whole undo', () async {
    final stale = await plan(root, PlanAction.complete);
    await add('2027-01-06', parent: week.id);
    await expectLater(
      repo.apply(stale),
      throwsA(isA<DomainValidationException>()),
    );
    final batch = await plan(
      root,
      PlanAction.complete,
      children: {
        week.id: const ChildDecision.complete(),
        day.id: const ChildDecision.cancel(),
      },
    );
    final receipt = (await repo.apply(batch))!;
    await calendar.updateTask(UpdateTaskInput(taskId: day.id, title: '他处改名'));
    final current = await repo.exportBackup();
    await expectLater(
      repo.undo(receipt),
      throwsA(isA<DomainValidationException>()),
    );
    expect(await repo.exportBackup(), current);
    expect(await db.select(db.planningBatches).get(), hasLength(1));
  });

  test('parent deferral keeps child periods unless selected; conflicts roll back the entire batch', () async {
    final next = await plan(
      TaskParent.task(week.id),
      PlanAction.defer,
      period: '2027-W01',
    );
    final receipt = (await repo.apply(next))!;
    expect((await repo.load()).tasks[day.id], day);
    await repo.undo(receipt);
    await add('2027-01-05', start: 615);
    final move = await plan(
      TaskParent.task(week.id),
      PlanAction.defer,
      period: '2027-W02',
      children: {day.id: const ChildDecision.reschedule('2027-01-05')},
    );
    final before = await repo.exportBackup();
    try {
      await repo.apply(move);
      fail('Unconfirmed conflict');
    } on ScheduleOverlapException catch (e) {
      expect(await repo.exportBackup(), before);
      await repo.apply(move, approvals: [e.approval]);
    }
    final data = await repo.load();
    expect(data.tasks[week.id]!.deferCount, 1);
    expect(data.tasks[day.id]!.deferCount, 0);
    expect(data.tasks[day.id]!.periodKey, '2027-01-05');
    expect(data.history.last.wasOverdue, isFalse);
    expect(data.recordsFor(day.id).single.action, 'reschedule');
    expect(data.recordsFor(week.id).first.wasOverdue, isTrue);
    expect((await db.select(db.syncOutbox).get()), isEmpty);
  });

  test('calendar, schedule, status, copy, delete and reminder share exactly one local timeline', () async {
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
    await calendar.updateTask(
      UpdateTaskInput(taskId: day.id, title: day.title),
    );
    await calendar.setTaskStatus(taskId: day.id, status: TaskStatus.todo);
    expect((await repo.load()).events, hasLength(2));
    await repo.schedule(day, (start: 610, end: 650, remind: 15));
    var current = (await repo.load()).tasks[day.id]!;
    expect(current.notifiedAtUtcMs, isNull);
    now = DateTime(2027, 1, 7);
    current = await calendar.deferTask(
      taskId: day.id,
      targetPeriodKey: '2027-01-08',
    );
    await repo.editTask(current, title: '改名');
    await calendar.softDeleteTask(week.id);
    current = (await repo.load()).tasks[day.id]!;
    expect(current.parent.isIndependent, isTrue);
    final copy = await repo.copyTask(current, '2027-01-09');
    expect(copy.id, isNot(day.id));
    expect(copy.deferCount, 0);
    expect(copy.originalPeriodKey, copy.periodKey);
    final data = await repo.load();
    expect(data.events.where((e) => e.taskId == day.id).map((e) => e.action), [
      'create',
      'schedule',
      'defer',
      'edit',
      'reparent',
    ]);
    final record = data.history.single;
    expect(record.wasOverdue, isTrue);
    expect(record.title, day.title);
    expect(record.path, ['论文', '实验']);
    expect(record.schedule?.start, 610);
    final tree = projection.time(data, now);
    expect(tree['record:${record.id}']!.task, isNull);
    expect(tree['task:${day.id}']!.task!.title, '改名');
    final backup = await repo.exportBackup();
    final readonly = PlanningTrial.readBackup(jsonEncode(backup), now);
    expect(readonly.history.single.id, record.id);
    expect(readonly.pathFor(readonly.tasks[day.id]!), isEmpty);
    expect(jsonEncode(backup), isNot(contains('notified_at')));
    expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
  });

  test('ten deferrals stay one task and ten closed visits across JSON and SQLite restoration', () async {
    final target = TaskParent.task(day.id);
    for (var i = 1; i <= 10; i++) {
      final to = Granularity.day.shiftPeriodKey(day.periodKey, i);
      final operation = await plan(target, PlanAction.defer, period: to);
      expect(await repo.apply(operation), isNotNull);
      expect(await repo.apply(operation), isNull);
      now = now.add(const Duration(days: 1));
    }
    await repo.editTask((await repo.load()).tasks[day.id]!, title: '已校对');
    await repo.apply(await plan(target, PlanAction.complete));
    final source = await repo.exportBackup();
    final targetDb = AppDatabase(NativeDatabase.memory());
    addTearDown(targetDb.close);
    final other = LocalPlanningRepository(targetDb, clock: () => now);
    await other.restore(jsonDecode(jsonEncode(source)) as Map<String, dynamic>);
    final data = await other.load();
    expect(data.tasks.values.where((t) => t.isDone).single.id, day.id);
    expect(data.tasks[day.id]!.deferCount, 10);
    expect(data.tasks[day.id]!.periodKey, '2027-01-14');
    expect(data.tasks[day.id]!.originalPeriodKey, day.originalPeriodKey);
    expect(
      data.eventsFor(day.id).where((e) => e.action == 'complete'),
      hasLength(1),
    );
    expect(data.recordsFor(day.id), hasLength(10));
    expect(data.history.map((r) => r.origin), [
      for (var i = 0; i < 10; i++)
        Granularity.day.shiftPeriodKey(day.periodKey, i),
    ]);
    expect(
      data.history.every((r) => r.title == day.title && !r.wasOverdue),
      isTrue,
    );
    final byTime = projection.time(data, now);
    expect(byTime.nodes.where((n) => n.task?.id == day.id), hasLength(1));
    expect(
      byTime.nodes.where((n) => n.record?.taskId == day.id),
      hasLength(10),
    );
    expect(
      projection
          .time(data, now, showHistory: false)
          .nodes
          .where((n) => n.record != null),
      isEmpty,
    );
    expect(
      projection.goals(data).nodes.where((n) => n.taskId == day.id),
      hasLength(1),
    );
    expect(
      await LocalTaskRepository(targetDb).getPendingReminderCandidates(now),
      isEmpty,
    );
    expect(await other.exportBackup(), equals(source));
  });

  test('unconfirmed restoration of a cancelled task cannot overwrite a new overlapping schedule', () async {
    await repo.apply(await plan(TaskParent.task(day.id), PlanAction.cancel));
    final conflict = await add(day.periodKey, start: 615);
    final reopen = await plan(TaskParent.task(day.id), PlanAction.reopen);
    final before = await repo.exportBackup();
    late ScheduleOverlapApproval decision;
    try {
      await repo.apply(reopen);
      fail('Expected an overlap confirmation');
    } on ScheduleOverlapException catch (e) {
      decision = e.approval;
    }
    expect(await repo.exportBackup(), before);
    await repo.schedule(conflict, (start: 610, end: 620, remind: null));
    await expectLater(
      repo.apply(reopen, approvals: [decision]),
      throwsA(isA<ScheduleOverlapException>()),
    );
    expect((await repo.load()).tasks[day.id]!.isCancelled, isTrue);
  });

  test('same-time conflicts inside one batch require all approvals and do not loop', () async {
    final second = await add('2027-01-05', parent: week.id);
    final batch = await plan(
      TaskParent.task(week.id),
      PlanAction.reschedule,
      period: '2027-W02',
      children: {
        day.id: const ChildDecision.reschedule('2027-01-12'),
        second.id: const ChildDecision.reschedule('2027-01-12'),
      },
    );
    final approvals = <ScheduleOverlapApproval>[];
    for (var i = 0; i < 2; i++) {
      try {
        await repo.apply(batch, approvals: approvals);
        fail('Every conflicting interval must be reviewed');
      } on ScheduleOverlapException catch (e) {
        approvals.add(e.approval);
      }
      expect((await repo.load()).history, isEmpty);
    }
    final result = await repo.apply(batch, approvals: approvals);
    expect(result!.changes, hasLength(3));
    expect((await repo.load()).history, hasLength(3));
    await repo.undo(result);
    expect((await repo.load()).tasks[second.id]!.periodKey, second.periodKey);
  });

  test('an inherited archive is projected only once and does not erase its stored parent', () async {
    await repo.apply(await plan(TaskParent.task(week.id), PlanAction.archive));
    final snapshot = await repo.load();
    final tree = projection.goals(snapshot);
    expect(tree['goal:${goal.id}']!.children, isEmpty);
    expect(tree['goal:${goal.id}']!.pendingBelow, 2);
    expect(tree['archive']!.children.single.taskId, week.id);
    expect(tree.ancestors('task:${day.id}'), ['task:${week.id}', 'archive']);
    expect(tree.nodes.where((n) => n.taskId == day.id), hasLength(1));
    expect(snapshot.pathFor(day), [goal.title, week.title]);
    expect(
      projection.time(snapshot, now)['task:${day.id}']!.archivedBy,
      week.title,
    );
    await repo.apply(
      await plan(TaskParent.task(week.id), PlanAction.unarchive),
    );
    expect(projection.goals(await repo.load())['archive'], isNull);
  });

  test('tampered operation fields, archives and counters fail before a single row is restored', () async {
    await repo.apply(await plan(TaskParent.task(week.id), PlanAction.archive));
    final backup = await repo.exportBackup();
    final clean = AppDatabase(NativeDatabase.memory());
    addTearDown(clean.close);
    final other = LocalPlanningRepository(clean);
    for (final key in [
      'title',
      'archived_at',
      'defer_count',
      'action',
      'operation_id',
      'wrong_scale',
    ]) {
      final fake = jsonDecode(jsonEncode(backup)) as Map<String, dynamic>;
      final tasks = (fake['tasks'] as List<Object?>)
          .cast<Map<String, dynamic>>();
      final events = (fake['plan_events'] as List<Object?>)
          .cast<Map<String, dynamic>>();
      final row = tasks.singleWhere((t) => t['id'] == week.id);
      final archived = events.singleWhere((e) => e['action'] == 'archive');
      switch (key) {
        case 'action':
          archived[key] = 'reopen';
        case 'wrong_scale':
          // The same key is valid in local_day, but not a week field.
          archived['from_period'] = archived['local_day'];
        case 'operation_id':
          archived[key] = events.firstWhere(
            (e) => e['task_id'] == week.id,
          )['operation_id'];
        case 'title':
          row[key] = '伪造标题';
        case 'archived_at':
          row[key] = null;
        case 'defer_count':
          row[key] = 7;
      }
      await expectLater(
        other.restore(fake),
        throwsA(isA<BackupValidationException>()),
      );
      expect((await other.load()).canRestore, isTrue);
    }
    expect(await other.restore(backup), 2);
  });
}
