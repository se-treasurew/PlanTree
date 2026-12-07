import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

void main() {
  late AppDatabase db;
  late LocalTaskRepository repo;
  late DateTime fakeNowUtc;
  late int idCounter;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    fakeNowUtc = DateTime.utc(2026, 11, 30, 8, 0, 0);
    idCounter = 0;
    repo = LocalTaskRepository(
      db,
      idGenerator: () => '019a0000-0000-7000-8000-${(++idCounter).toString().padLeft(12, '0')}',
      clockUtc: () => fakeNowUtc,
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('Schema, Foreign Keys & CHECK constraints', () {
    test('enables PRAGMA foreign_keys and enforces SQLite CHECK constraints', () async {
      final List<QueryRow> fkRows =
          await db.customSelect('PRAGMA foreign_keys').get();
      expect(fkRows.single.read<int>('foreign_keys'), 1);

      // Direct SQL bypass attempts must still fail at SQLite CHECK level:
      // 1) Half-paired schedule (start without end)
      await expectLater(
        db.customStatement(
          'INSERT INTO tasks (id, title, granularity, period_key, '
          'original_period_key, start_minute, created_at, updated_at) '
          "VALUES ('bad-1', 'Bad', 1, '2026-11-30', '2026-11-30', 60, 1, 1)",
        ),
        throwsA(isA<SqliteException>()),
      );

      // 2) Non-day task with schedule
      await expectLater(
        db.customStatement(
          'INSERT INTO tasks (id, title, granularity, period_key, '
          'original_period_key, start_minute, end_minute, created_at, updated_at) '
          "VALUES ('bad-2', 'Bad', 2, '2026-W49', '2026-W49', 60, 90, 1, 1)",
        ),
        throwsA(isA<SqliteException>()),
      );

      // 3) DONE task missing completed_at
      await expectLater(
        db.customStatement(
          'INSERT INTO tasks (id, title, granularity, period_key, '
          'original_period_key, status, created_at, updated_at) '
          "VALUES ('bad-3', 'Bad', 1, '2026-11-30', '2026-11-30', 1, 1, 1)",
        ),
        throwsA(isA<SqliteException>()),
      );

      // 4) Non-existent parent_id rejected by FK
      await expectLater(
        db.customStatement(
          'INSERT INTO tasks (id, title, parent_id, granularity, period_key, '
          'original_period_key, created_at, updated_at) '
          "VALUES ('bad-4', 'Bad', 'missing-parent', 1, '2026-11-30', '2026-11-30', 1, 1)",
        ),
        throwsA(isA<SqliteException>()),
      );
    });
  });

  group('Parent Deletion, Relations, Reorder, Defer & Copy', () {
    test('parent guard requires the observed parent and preserves other edits', () async {
      final TaskItem originalParent = await repo.createTask(
        const CreateTaskInput(
          title: '周目标',
          granularity: Granularity.week,
          periodKey: '2026-W49',
        ),
      );
      final TaskItem nextParent = await repo.createTask(
        const CreateTaskInput(
          title: '年目标',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      final TaskItem task = await repo.createTask(
        const CreateTaskInput(
          title: '日计划',
          granularity: Granularity.day,
          periodKey: '2026-11-30',
        ),
      );
      await repo.updateTask(UpdateTaskInput(taskId: task.id, note: '已同步备注'));

      final TaskItem attached = await repo.updateTask(
        UpdateTaskInput(
          taskId: task.id,
          parentId: originalParent.id,
          expectedParentId: null,
        ),
      );
      expect(attached.parentId, originalParent.id);
      expect(attached.note, '已同步备注');

      fakeNowUtc = DateTime.utc(2026, 11, 30, 8, 15);
      await expectLater(
        repo.updateTask(
          UpdateTaskInput(
            taskId: task.id,
            parentId: nextParent.id,
            expectedParentId: null,
            note: '过时写入',
          ),
        ),
        throwsA(isA<DomainValidationException>()),
      );
      final TaskItem? afterRejection = await repo.getById(task.id);
      expect(afterRejection?.parentId, attached.parentId);
      expect(afterRejection?.note, attached.note);
      expect(afterRejection?.updatedAtUtcMs, attached.updatedAtUtcMs);

      final TaskItem moved = await repo.updateTask(
        UpdateTaskInput(
          taskId: task.id,
          parentId: nextParent.id,
          expectedParentId: originalParent.id,
        ),
      );
      expect(moved.parentId, nextParent.id);
      await expectLater(
        repo.updateTask(
          UpdateTaskInput(
            taskId: task.id,
            parentId: null,
            expectedParentId: originalParent.id,
          ),
        ),
        throwsA(isA<DomainValidationException>()),
      );
      expect((await repo.getById(task.id))?.parentId, nextParent.id);

      final TaskItem detached = await repo.updateTask(
        UpdateTaskInput(
          taskId: task.id,
          parentId: null,
          expectedParentId: nextParent.id,
        ),
      );
      expect(detached.parentId, isNull);
      expect(detached.note, attached.note);
    });

    test('guarded parent updates still reject deleted tasks and invalid parents', () async {
      final TaskItem parent = await repo.createTask(
        const CreateTaskInput(
          title: '周目标',
          granularity: Granularity.week,
          periodKey: '2026-W49',
        ),
      );
      final TaskItem task = await repo.createTask(
        const CreateTaskInput(
          title: '日计划',
          granularity: Granularity.day,
          periodKey: '2026-11-30',
        ),
      );
      await repo.softDeleteTask(parent.id);
      final UpdateTaskInput input = UpdateTaskInput(
        taskId: task.id,
        parentId: parent.id,
        expectedParentId: null,
      );

      await expectLater(
        repo.updateTask(input),
        throwsA(isA<InvalidParentRelationException>()),
      );
      expect((await repo.getById(task.id))?.parentId, isNull);
      await repo.softDeleteTask(task.id);
      await expectLater(
        repo.updateTask(input),
        throwsA(isA<TaskNotFoundException>()),
      );
    });

    test('schedule guard preserves unrelated edits and rejects newer schedules', () async {
      final TaskItem task = await repo.createTask(const CreateTaskInput(
        title: '原任务',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 540,
        endMinute: 570,
        remindOffsetMinutes: 15,
      ));
      await repo.updateTask(UpdateTaskInput(taskId: task.id, title: '另一端改名'));
      final TaskItem updated = await repo.updateTask(UpdateTaskInput(
        taskId: task.id,
        startMinute: 600,
        endMinute: 630,
        expectedSchedule: task,
      ));
      expect(updated.title, '另一端改名');
      expect(updated.remindOffsetMinutes, 15);

      await expectLater(
        repo.updateTask(UpdateTaskInput(
          taskId: task.id, clearSchedule: true, expectedSchedule: task,
        )),
        throwsA(isA<DomainValidationException>()),
      );
      expect((await repo.getById(task.id))?.startMinute, 600);
      await repo.softDeleteTask(task.id);
      await expectLater(
        repo.updateTask(UpdateTaskInput(
          taskId: task.id, clearSchedule: true, expectedSchedule: updated,
        )),
        throwsA(isA<TaskNotFoundException>()),
      );
    });

    test('softDeleteTask detaches live direct children atomically while preserving grandchildren', () async {
      final TaskItem year = await repo.createTask(
        const CreateTaskInput(
          title: '2026 年度目标',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      final TaskItem month = await repo.createTask(
        CreateTaskInput(
          title: '11 月目标',
          parentId: year.id,
          granularity: Granularity.month,
          periodKey: '2026-11',
        ),
      );
      final TaskItem day = await repo.createTask(
        CreateTaskInput(
          title: '当日推进',
          parentId: month.id,
          granularity: Granularity.day,
          periodKey: '2026-11-30',
        ),
      );

      expect(await repo.countDirectLiveChildren(year.id), 1);

      fakeNowUtc = DateTime.utc(2026, 11, 30, 9, 30, 0);
      final int detached = await repo.softDeleteTask(year.id);
      expect(detached, 1);

      // Parent soft-deleted and hidden from normal queries
      expect(await repo.getById(year.id), isNull);
      final TaskItem? deletedParent =
          await repo.getById(year.id, includeDeleted: true);
      expect(deletedParent, isNotNull);
      expect(deletedParent!.deletedAtUtcMs, fakeNowUtc.millisecondsSinceEpoch);
      expect(deletedParent.updatedAtUtcMs, fakeNowUtc.millisecondsSinceEpoch);

      // Direct child detached and updated_at bumped; grandchild intact!
      final TaskItem? monthAfter = await repo.getById(month.id);
      expect(monthAfter, isNotNull);
      expect(monthAfter!.parentId, isNull);
      expect(monthAfter.updatedAtUtcMs, fakeNowUtc.millisecondsSinceEpoch);

      final TaskItem? dayAfter = await repo.getById(day.id);
      expect(dayAfter, isNotNull);
      expect(dayAfter!.parentId, month.id);
    });

    test('resets notified_at on reschedule/defer and does NOT pollute updated_at when marking notified', () async {
      final TaskItem day = await repo.createTask(
        const CreateTaskInput(
          title: '跨午夜提醒测试',
          granularity: Granularity.day,
          periodKey: '2026-12-01',
          startMinute: 10,
          endMinute: 40,
          remindOffsetMinutes: 30,
        ),
      );

      // Appears in reminder candidate scan on previous night 23:40
      final List<TaskItem> candidates = await repo.getPendingReminderCandidates(
        DateTime(2026, 11, 30, 23, 40),
      );
      expect(candidates.map((TaskItem t) => t.id), contains(day.id));

      // Mark notified: MUST NOT mutate updated_at!
      final int originalUpdatedAt = day.updatedAtUtcMs;
      final DateTime notifiedTime = DateTime.utc(2026, 11, 30, 15, 40);
      final bool marked = await repo.markNotifiedIfScheduleMatches(
        taskId: day.id,
        expectedPeriodKey: '2026-12-01',
        expectedStartMinute: 10,
        expectedRemindOffsetMinutes: 30,
        notifiedAtUtc: notifiedTime,
      );
      expect(marked, isTrue);

      final TaskItem afterMark = (await repo.getById(day.id))!;
      expect(afterMark.notifiedAtUtcMs, notifiedTime.millisecondsSinceEpoch);
      expect(afterMark.updatedAtUtcMs, originalUpdatedAt);

      // Second mark attempt fails cleanly because notified_at is no longer null
      expect(
        await repo.markNotifiedIfScheduleMatches(
          taskId: day.id,
          expectedPeriodKey: '2026-12-01',
          expectedStartMinute: 10,
          expectedRemindOffsetMinutes: 30,
          notifiedAtUtc: notifiedTime.add(const Duration(seconds: 30)),
        ),
        isFalse,
      );

      // Changing startMinute clears notified_at in the same transaction
      fakeNowUtc = DateTime.utc(2026, 12, 1, 1, 0);
      final TaskItem rescheduled = await repo.updateTask(
        UpdateTaskInput(
          taskId: day.id,
          startMinute: 60,
          endMinute: 90,
        ),
      );
      expect(rescheduled.notifiedAtUtcMs, isNull);
      expect(rescheduled.updatedAtUtcMs, fakeNowUtc.millisecondsSinceEpoch);

      // Mismatched schedule guard prevents writing stale notification
      expect(
        await repo.markNotifiedIfScheduleMatches(
          taskId: day.id,
          expectedPeriodKey: '2026-12-01',
          expectedStartMinute: 10, // stale startMinute!
          expectedRemindOffsetMinutes: 30,
          notifiedAtUtc: DateTime.utc(2026, 12, 1, 1, 1),
        ),
        isFalse,
      );

      // Clearing schedule atomically clears start, end, remind, and notified_at
      final TaskItem unscheduled = await repo.updateTask(
        UpdateTaskInput(taskId: day.id, clearSchedule: true),
      );
      expect(unscheduled.startMinute, isNull);
      expect(unscheduled.endMinute, isNull);
      expect(unscheduled.remindOffsetMinutes, isNull);
      expect(unscheduled.notifiedAtUtcMs, isNull);
    });

    test('supports defer, catch-up completion, copy, and sort_order rebalance', () async {
      final TaskItem week = await repo.createTask(
        const CreateTaskInput(
          title: '本周目标',
          granularity: Granularity.week,
          periodKey: '2026-W49',
        ),
      );
      final TaskItem d1 = await repo.createTask(
        CreateTaskInput(
          title: '任务 A',
          color: TaskColor.blue,
          parentId: week.id,
          granularity: Granularity.day,
          periodKey: '2026-11-29',
          startMinute: 540,
          endMinute: 570,
          remindOffsetMinutes: 10,
        ),
      );
      final TaskItem d2 = await repo.createTask(
        const CreateTaskInput(
          title: '任务 B',
          granularity: Granularity.day,
          periodKey: '2026-11-29',
        ),
      );
      final TaskItem d3 = await repo.createTask(
        const CreateTaskInput(
          title: '任务 C',
          granularity: Granularity.day,
          periodKey: '2026-11-29',
        ),
      );

      // Force precision exhaustion rebalance when inserting d3 between d1 and d2
      await repo.reorderTask(
        taskId: d2.id,
        beforeSortOrder: d1.sortOrder,
        afterSortOrder: d1.sortOrder + 0.000001,
      );
      final List<TaskItem> rebalanced =
          await repo.getByPeriod(Granularity.day, '2026-11-29');
      expect(
        rebalanced.map((TaskItem t) => t.id).toList(),
        <String>[d1.id, d2.id, d3.id],
      );
      expect(rebalanced[1].sortOrder - rebalanced[0].sortOrder, 1024.0);

      // Defer d1 forward
      fakeNowUtc = DateTime.utc(2026, 11, 30, 10, 0);
      final TaskItem deferred = await repo.deferTask(
        taskId: d1.id,
        targetPeriodKey: '2026-12-01',
      );
      expect(deferred.periodKey, '2026-12-01');
      expect(deferred.originalPeriodKey, '2026-11-29');
      expect(deferred.deferCount, 1);
      expect(deferred.parentId, week.id);
      expect(deferred.color, TaskColor.blue);

      // Copy deferred task to 2026-12-02 -> resets deferCount & originalPeriodKey
      final TaskItem copy = await repo.copyTaskToPeriod(
        sourceTaskId: deferred.id,
        targetPeriodKey: '2026-12-02',
      );
      expect(copy.id, isNot(deferred.id));
      expect(copy.periodKey, '2026-12-02');
      expect(copy.originalPeriodKey, '2026-12-02');
      expect(copy.deferCount, 0);
      expect(copy.parentId, week.id);
      expect(copy.startMinute, 540);
      expect(copy.endMinute, 570);
      expect(copy.remindOffsetMinutes, 10);
      expect(copy.color, TaskColor.blue);

      // Catch-up complete d2 (still on 2026-11-29)
      final TaskItem done = await repo.setTaskStatus(
        taskId: d2.id,
        status: TaskStatus.done,
      );
      expect(done.status, TaskStatus.done);
      expect(done.periodKey, '2026-11-29');
      expect(done.deferCount, 0);
      expect(done.completedAtUtcMs, fakeNowUtc.millisecondsSinceEpoch);
    });
  });

  group('Versioned JSON Backup Export & Empty-DB Restore', () {
    test('exports without notified_at and restores child-before-parent JSON in granularity DESC order', () async {
      final TaskItem year = await repo.createTask(
        const CreateTaskInput(
          title: '年度任务',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      final TaskItem day = await repo.createTask(
        CreateTaskInput(
          title: '子日任务',
          color: TaskColor.orange,
          parentId: year.id,
          granularity: Granularity.day,
          periodKey: '2026-11-30',
          startMinute: 600,
          endMinute: 630,
          remindOffsetMinutes: 0,
        ),
      );
      await repo.markNotifiedIfScheduleMatches(
        taskId: day.id,
        expectedPeriodKey: '2026-11-30',
        expectedStartMinute: 600,
        expectedRemindOffsetMinutes: 0,
        notifiedAtUtc: DateTime.utc(2026, 11, 30, 2, 0),
      );

      // Historical deleted child referencing deleted parent (allowed in backup)
      final TaskItem delParent = await repo.createTask(
        const CreateTaskInput(
          title: '已删月任务',
          granularity: Granularity.month,
          periodKey: '2026-10',
        ),
      );
      final TaskItem delChild = await repo.createTask(
        CreateTaskInput(
          title: '已删日任务',
          parentId: delParent.id,
          granularity: Granularity.day,
          periodKey: '2026-10-15',
        ),
      );
      await repo.softDeleteTask(delChild.id);
      await repo.softDeleteTask(delParent.id);

      final Map<String, dynamic> exported = await repo.exportBackupPayload();
      expect(exported['format_version'], 1);
      final List<dynamic> exportedTasks = exported['tasks'] as List<dynamic>;
      expect(exportedTasks, hasLength(4));
      for (final dynamic entry in exportedTasks) {
        expect(
          (entry as Map<String, dynamic>).containsKey('notified_at'),
          isFalse,
        );
      }

      // Shuffle so children explicitly appear BEFORE parents in the payload
      final Map<String, dynamic> reversedPayload = <String, dynamic>{
        'format_version': 1,
        'tasks': exportedTasks.reversed.toList(),
      };

      // Restore into a brand-new empty DB succeeds under PRAGMA foreign_keys = ON
      final AppDatabase freshDb = AppDatabase(NativeDatabase.memory());
      addTearDown(freshDb.close);
      final LocalTaskRepository freshRepo = LocalTaskRepository(freshDb);

      final int restoredCount =
          await freshRepo.restoreFromBackupPayload(reversedPayload);
      expect(restoredCount, 4);

      final TaskItem restoredDay = (await freshRepo.getById(day.id))!;
      expect(restoredDay.parentId, year.id);
      expect(restoredDay.notifiedAtUtcMs, isNull);
      expect(restoredDay.color, TaskColor.orange);
      expect((await freshRepo.getById(year.id))?.color, isNull);

      // Non-empty DB rejects second restore
      await expectLater(
        freshRepo.restoreFromBackupPayload(reversedPayload),
        throwsA(isA<RestoreNotAllowedException>()),
      );
    });

    test('rejects restore when table only contains soft-deleted rows and rolls back invalid payloads', () async {
      // Table with ONLY a soft-deleted row is still non-empty -> reject restore
      final TaskItem onlyDeleted = await repo.createTask(
        const CreateTaskInput(
          title: '将被软删',
          granularity: Granularity.day,
          periodKey: '2026-11-30',
        ),
      );
      await repo.softDeleteTask(onlyDeleted.id);

      await expectLater(
        repo.restoreFromBackupPayload(<String, dynamic>{
          'format_version': 1,
          'tasks': <dynamic>[],
        }),
        throwsA(isA<RestoreNotAllowedException>()),
      );

      // Fresh empty DB: invalid payloads must roll back completely (0 rows)
      final AppDatabase emptyDb = AppDatabase(NativeDatabase.memory());
      addTearDown(emptyDb.close);
      final LocalTaskRepository emptyRepo = LocalTaskRepository(emptyDb);

      // 1) Unknown version
      await expectLater(
        emptyRepo.restoreFromBackupPayload(<String, dynamic>{
          'format_version': 99,
          'tasks': <dynamic>[],
        }),
        throwsA(isA<BackupValidationException>()),
      );

      // 2) Live task pointing to soft-deleted parent
      await expectLater(
        emptyRepo.restoreFromBackupPayload(<String, dynamic>{
          'format_version': 1,
          'tasks': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'y1',
              'title': 'Deleted Year',
              'note': null,
              'parent_id': null,
              'granularity': 4,
              'period_key': '2026',
              'original_period_key': '2026',
              'defer_count': 0,
              'start_minute': null,
              'end_minute': null,
              'remind_offset_minutes': null,
              'status': 0,
              'sort_order': 1024.0,
              'created_at': 1000,
              'updated_at': 2000,
              'completed_at': null,
              'deleted_at': 2000,
            },
            <String, dynamic>{
              'id': 'd1',
              'title': 'Live Day pointing to Deleted Year',
              'note': null,
              'parent_id': 'y1',
              'granularity': 1,
              'period_key': '2026-11-30',
              'original_period_key': '2026-11-30',
              'defer_count': 0,
              'start_minute': null,
              'end_minute': null,
              'remind_offset_minutes': null,
              'status': 0,
              'sort_order': 1024.0,
              'created_at': 1000,
              'updated_at': 1000,
              'completed_at': null,
              'deleted_at': null,
            },
          ],
        }),
        throwsA(isA<BackupValidationException>()),
      );

      // 3) Violates strict granularity partial order (WEEK -> DAY parent)
      await expectLater(
        emptyRepo.restoreFromBackupPayload(<String, dynamic>{
          'format_version': 1,
          'tasks': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'd1',
              'title': 'Day',
              'note': null,
              'parent_id': null,
              'granularity': 1,
              'period_key': '2026-11-30',
              'original_period_key': '2026-11-30',
              'defer_count': 0,
              'start_minute': null,
              'end_minute': null,
              'remind_offset_minutes': null,
              'status': 0,
              'sort_order': 1024.0,
              'created_at': 1000,
              'updated_at': 1000,
              'completed_at': null,
              'deleted_at': null,
            },
            <String, dynamic>{
              'id': 'w1',
              'title': 'Week illegally under Day',
              'note': null,
              'parent_id': 'd1',
              'granularity': 2,
              'period_key': '2026-W49',
              'original_period_key': '2026-W49',
              'defer_count': 0,
              'start_minute': null,
              'end_minute': null,
              'remind_offset_minutes': null,
              'status': 0,
              'sort_order': 1024.0,
              'created_at': 1000,
              'updated_at': 1000,
              'completed_at': null,
              'deleted_at': null,
            },
          ],
        }),
        throwsA(isA<BackupValidationException>()),
      );

      // Verify emptyDb remained 100% clean (0 rows inserted)
      final List<TaskItem> remaining = await emptyRepo.getAllLive();
      expect(remaining, isEmpty);
    });
  });

  test('checks color keys and leaves other fields intact on edit', () async {
    final TaskItem task = await repo.createTask(
      const CreateTaskInput(
        title: '标记任务',
        color: TaskColor.red,
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 540,
        endMinute: 600,
        remindOffsetMinutes: 15,
      ),
    );
    await expectLater(
      db.customStatement('UPDATE tasks SET color_key = ?', <Object>['pink']),
      throwsA(isA<SqliteException>()),
    );
    await expectLater(
      repo.updateTask(UpdateTaskInput(taskId: task.id, color: 'pink')),
      throwsA(isA<DomainValidationException>()),
    );
    await repo.updateTask(UpdateTaskInput(taskId: task.id, title: '保留色标'));
    expect((await repo.getById(task.id))?.color, TaskColor.red);
    final TaskItem cleared = await repo.updateTask(
      UpdateTaskInput(taskId: task.id, color: null),
    );
    expect(cleared.color, isNull);
    expect(cleared.startMinute, task.startMinute);
    expect(cleared.endMinute, task.endMinute);
    expect(cleared.remindOffsetMinutes, task.remindOffsetMinutes);
  });

  test('rejects invalid backup color before writing any rows', () async {
    final TaskItem colored = await repo.createTask(
      const CreateTaskInput(
        title: '标记任务',
        color: TaskColor.yellow,
        granularity: Granularity.day,
        periodKey: '2026-11-30',
      ),
    );
    final Map<String, dynamic> payload = await repo.exportBackupPayload();
    final List<dynamic> entries = payload['tasks'] as List<dynamic>;
    final Map<String, dynamic> row = entries.single as Map<String, dynamic>;
    expect(row['color_key'], colored.color?.key);

    final AppDatabase freshDb = AppDatabase(NativeDatabase.memory());
    addTearDown(freshDb.close);
    final LocalTaskRepository freshRepo = LocalTaskRepository(freshDb);
    for (final Object invalid in <Object>['pink', 1]) {
      row['color_key'] = invalid;
      await expectLater(
        freshRepo.restoreFromBackupPayload(payload),
        throwsA(isA<BackupValidationException>()),
      );
      expect(await freshRepo.getAllLive(), isEmpty);
    }
  });
}
