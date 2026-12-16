import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/domain/models/canvas_board.dart';
import 'package:plantree/domain/models/domain_exception.dart';

const a = (x: -176.25, y: 204.0, locked: true);
const b = (x: 84.0, y: -300.5, locked: false);

Future<AppDatabase> openV6(File file) async {
  final schema = jsonDecode(
    await File('drift_schemas/drift_schema_v6.json').readAsString(),
  ) as Map<String, dynamic>;
  return AppDatabase(
    NativeDatabase(
      file,
      setup: (raw) {
        for (final entity
            in (schema['fixed_sql'] as List<Object?>)
                .cast<Map<String, dynamic>>()) {
          for (final statement
              in (entity['sql'] as List<Object?>)
                  .cast<Map<String, dynamic>>()) {
            if (statement['dialect'] == 'sqlite') {
              raw.execute(statement['sql'] as String);
            }
          }
        }
        raw.execute('''INSERT INTO tasks
        (id,title,granularity,period_key,original_period_key,created_at,updated_at)
        VALUES('week','周计划',2,'2026-W53','2026-W53',1,2)''');
        raw.execute('''INSERT INTO tasks
        (id,title,granularity,period_key,original_period_key,created_at,updated_at,
        parent_id,start_minute,end_minute,remind_offset_minutes,notified_at,plan_revision_id)
        VALUES('day','核对结果',1,'2026-12-31','2026-12-31',1,4,
        'week',560,600,10,5,'revision')''');
        raw.execute('''INSERT INTO plan_events
        (id,task_id,action,occurred_at,local_day,title,parent_path,
        from_period,to_period,before_schedule,after_schedule,before_status,after_status)
        VALUES('revision','day','create',1,'2026-12-31','核对结果','["周计划"]',
        '2026-12-31','2026-12-31','{}','{}',0,0)''');
        raw.execute(
          "INSERT INTO sync_meta VALUES ('account_id','test'),('planning_protocol','2')",
        );
        raw.execute("""INSERT INTO sync_outbox VALUES
        (17,'task','day',9,'{"id":"day"}','["title"]',4)""");
        raw.execute('PRAGMA user_version=6');
      },
    ),
  );
}

void main() {
  test(
    'v6 and repeated upgrades preserve queued work, events and reminders',
    () async {
      final directory = await Directory.systemTemp.createTemp('plantree_v6_');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/layout.sqlite');
      var db = await openV6(file);
      try {
        final layouts = LocalPlanningRepository(db).layouts;
        final first = await layouts.load('goal');
        expect(first.free, isFalse);
        expect(first.positions, isEmpty);
        await layouts.save(
          first,
          free: true,
          updates: {'task:week': a, 'task:day': b},
        );
        await db.close();
        db = AppDatabase(
          NativeDatabase(
            file,
            setup: (raw) {
              raw.execute('PRAGMA user_version=6');
            },
          ),
        );
        final board = await LocalPlanningRepository(db).layouts.load('goal');
        expect(board.free, isTrue);
        expect(board.positions, {'task:week': a, 'task:day': b});
        expect(
          (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
            'user_version',
          ),
          7,
        );
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        final task = await (db.select(
          db.tasks,
        )..where((t) => t.id.equals('day'))).getSingle();
        expect(task.parentId, 'week');
        expect(task.updatedAt, 4);
        expect(task.notifiedAt, 5);
        expect(task.planRevisionId, 'revision');
        expect((await db.select(db.planEvents).getSingle()).id, 'revision');
        final queued = await db.select(db.syncOutbox).getSingle();
        expect(queued.revision, 17);
        expect(queued.payload, '{"id":"day"}');
        expect(queued.baseVersion, 9);
        await expectLater(
          db.customStatement("UPDATE tasks SET title='越界写入' WHERE id='day'"),
          throwsA(
            predicate<Object>(
              (e) => e.toString().contains('unscoped planning change'),
            ),
          ),
        );
      } finally {
        await db.close();
      }
    },
  );

  test('goal and month boards are local to one workspace and excluded from backups', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final repo = LocalPlanningRepository(db);
    final layouts = repo.layouts;
    const week = 'period:2026-W53';
    try {
      await repo.saveGoal(title: '计划');
      final backup = await repo.exportBackup();
      final december = await layouts.load(
        CanvasBoard.timeKey(DateTime(2026, 12)),
      );
      final first = await layouts.save(
        december,
        free: true,
        updates: {week: a},
      );
      final off = await layouts.save(first, free: false);
      expect(off.positions[week], a);
      final january = await layouts.load(
        CanvasBoard.timeKey(DateTime(2027, 1)),
      );
      expect(january.positions, isEmpty);
      await layouts.save(january, free: true, updates: {week: b});
      expect((await layouts.load(december.key)).positions[week], a);
      expect((await layouts.load(january.key)).positions[week], b);
      expect((await layouts.load('goal')).positions, isEmpty);
      expect(await repo.exportBackup(), backup);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      expect(await db.select(db.planningBatches).get(), isEmpty);
    } finally {
      await db.close();
    }
    final other = AppDatabase(NativeDatabase.memory());
    addTearDown(other.close);
    final board = await LocalPlanningRepository(other).layouts
        .load('time:2027-01');
    expect(board.free, isFalse);
    expect(board.positions, isEmpty);
  });

  test(
    'an unupgraded sync account cannot read or write planning layouts',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final layouts = LocalPlanningRepository(db).layouts;
      final empty = await layouts.load('goal');
      await db.customStatement(
        "INSERT INTO sync_meta VALUES ('account_id', 'legacy-account')",
      );
      final rejected = throwsA(isA<DomainValidationException>());
      await expectLater(layouts.load('goal'), rejected);
      await expectLater(
        layouts.save(empty, free: true, updates: {'item': a}),
        rejected,
      );
      expect(await db.select(db.canvasBoards).get(), isEmpty);
      expect(await db.select(db.canvasPositions).get(), isEmpty);
    },
  );

  test(
    'concurrent moves from the same revision have exactly one winner',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final one = LocalPlanningRepository(db).layouts;
      final two = LocalPlanningRepository(db).layouts;
      final before = await one.load('goal');
      final other = await two.load('goal');
      Future<CanvasBoard?> submit(Future<CanvasBoard> request) async {
        try {
          return await request;
        } on DomainValidationException {
          return null;
        }
      }

      final answers = await Future.wait([
        submit(one.save(before, free: true, updates: {'first': a})),
        submit(two.save(other, free: true, updates: {'second': b})),
      ]);
      final winner = answers.nonNulls.single;
      final loaded = await one.load('goal');
      expect(loaded.positions, winner.positions);
      expect(loaded.positions.length, 1);
      expect(loaded.revision, 1);
    },
  );

  test(
    'stale, locked and interrupted edits cannot save half of a move',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final layouts = LocalPlanningRepository(db).layouts;
      final empty = await layouts.load('goal');
      final board = await layouts.save(
        empty,
        free: true,
        updates: {'one': b, 'two': a},
      );
      await expectLater(
        layouts.save(empty, free: false),
        throwsA(isA<DomainValidationException>()),
      );
      expect(
        () => board.changed(free: true, updates: {'two': b}),
        throwsA(isA<DomainValidationException>()),
      );
      await db.customStatement('''CREATE TRIGGER stop_move
      BEFORE INSERT ON canvas_positions WHEN NEW.node_id='bad'
      BEGIN SELECT RAISE(ABORT,'interrupted'); END''');
      await expectLater(
        layouts.save(board, free: false, updates: {'one': a, 'bad': b}),
        throwsA(predicate<Object>((e) => e.toString().contains('interrupted'))),
      );
      final result = await layouts.load('goal');
      expect(result.free, isTrue);
      expect(result.revision, board.revision);
      expect(result.positions, board.positions);
      final unlocked = await layouts.save(
        result,
        free: true,
        updates: {'two': (x: a.x, y: a.y, locked: false)},
      );
      await layouts.save(unlocked, free: true, updates: {'two': b, 'one': a});
      expect((await layouts.load('goal')).positions, {'one': a, 'two': b});
    },
  );
}
