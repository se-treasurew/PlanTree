import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';

const _batch =
    '{"request":{"epoch":"test","device_id":"desktop","batch_id":"flight"},'
    '"revisions":[41]}';

Future<File> _tempFile() async {
  final temp = await Directory.systemTemp.createTemp('plantree_planning_');
  addTearDown(() => temp.delete(recursive: true));
  return File('${temp.path}/legacy.db');
}

Future<AppDatabase> _open(
  File file, {
  bool emptyQueue = false,
  bool fail = false,
}) async {
  final schema = jsonDecode(
    await File('drift_schemas/drift_schema_v4.json').readAsString(),
  ) as Map<String, dynamic>;
  final statements = [
    for (final entity
        in (schema['fixed_sql'] as List<Object?>).cast<Map<String, dynamic>>())
      for (final item
          in (entity['sql'] as List<Object?>).cast<Map<String, dynamic>>())
        if (item['dialect'] == 'sqlite') item['sql'] as String,
  ];
  return AppDatabase(
    NativeDatabase(
      file,
      setup: (db) {
        db.execute('PRAGMA foreign_keys=ON');
        for (final sql in statements) {
          db.execute(sql);
        }
        db.execute(
          '''INSERT INTO tasks
      (id,title,granularity,period_key,original_period_key,created_at,updated_at,
       deleted_at,server_version,sync_dirty,last_modified_by,color_key)
      VALUES ('t','title',2,'2026-W53','2026-W49',1,2,3,18,1,'desktop','red')''',
        );
        db.execute(
          "INSERT INTO sync_meta VALUES ('account_id','user-a'),"
          "('sync_epoch','test'),('last_pulled_seq','19')",
        );
        db.execute('''INSERT INTO sync_outbox VALUES
        (41,'task','t',18,'{"title":"title"}','["title"]',2),
        (87,'preferences','preferences',1,'{}','[]',3)''');
        db.execute('DELETE FROM sync_outbox WHERE revision=87');
        if (emptyQueue) {
          db.execute('DELETE FROM sync_outbox');
        } else {
          db.execute("INSERT INTO sync_meta VALUES ('inflight_batch', ?)", [
            _batch,
          ]);
        }
        db.execute("INSERT INTO sync_shadows VALUES ('task','t','{}')");
        db.execute(
          "INSERT INTO sync_conflicts VALUES ('c','t','note','a','b',5,NULL)",
        );
        db.execute('''CREATE TRIGGER sync_tasks_insert AFTER INSERT ON tasks
        BEGIN SELECT RAISE(ABORT,'old trigger'); END''');
        if (fail) db.execute('CREATE TABLE idx_plan_events_period (id TEXT)');
        db.execute('PRAGMA user_version=4');
      },
    ),
  );
}

void main() {
  for (final empty in [false, true]) {
    test(
      'v4 keeps sync metadata and original revision sequence, empty=$empty',
      () async {
        final db = await _open(await _tempFile(), emptyQueue: empty);
        addTearDown(db.close);
        final task = await db.select(db.tasks).getSingle();
        expect(task.deletedAt, 3);
        expect(task.updatedAt, 2);
        expect(task.serverVersion, 18);
        expect(task.syncDirty, 1);
        expect(task.lastModifiedBy, 'desktop');
        expect(task.colorKey, 'red');
        expect(task.planRevisionId, isNull);
        expect(task.goalId, isNull);
        expect((await db.select(db.syncShadows).getSingle()).entityId, 't');
        expect((await db.select(db.syncConflicts).getSingle()).localValue, 'a');
        final queue = await db.select(db.syncOutbox).get();
        if (empty) {
          expect(queue, isEmpty);
        } else {
          expect(queue.single.revision, 41);
          expect(queue.single.baseVersion, 18);
          expect(queue.single.payload, '{"title":"title"}');
          expect(queue.single.fields, '["title"]');
          final backend = DriftSyncBackend(db);
          expect(
            await backend.preparePush('test', 'desktop'),
            (jsonDecode(_batch) as Map<String, dynamic>)['request'],
          );
        }
        await db.customStatement(
          "INSERT INTO app_settings VALUES ('week_view_enabled',0)",
        );
        expect(
          (await db
                  .customSelect('SELECT MAX(revision) AS rev FROM sync_outbox')
                  .getSingle())
              .read<int>('rev'),
          88,
        );
        for (final type in ['goal', 'plan_event']) {
          await db.customStatement(
            'INSERT INTO sync_shadows VALUES (?, ?, ?)',
            [type, 'x', '{}'],
          );
          await db.customStatement(
            'INSERT INTO sync_outbox VALUES (NULL,?,?,0,?,?,1)',
            [type, 'x', '{}', '[]'],
          );
        }
        await expectLater(
          db.customStatement(
            "INSERT INTO sync_shadows VALUES ('invalid','x','{}')",
          ),
          throwsA(anything),
        );
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        expect(
          (await db.customSelect('PRAGMA integrity_check').getSingle())
              .read<String>('integrity_check'),
          'ok',
        );
      },
    );
  }

  test(
    'failure after rebuilding the queue rolls back DDL, data and triggers',
    () async {
      final file = await _tempFile();
      final first = await _open(file, fail: true);
      try {
        await expectLater(
          first.select(first.tasks).get(),
          throwsA(
            predicate<Object>(
              (e) => e.toString().contains('idx_plan_events_period'),
            ),
          ),
        );
      } finally {
        await first.close();
      }

      final retry = AppDatabase(
        NativeDatabase(
          file,
          setup: (db) {
            expect(db.select('PRAGMA user_version').single.values.single, 4);
            expect(
              db.select(
                "SELECT * FROM sqlite_master WHERE name='long_term_goals'",
              ),
              isEmpty,
            );
            expect(
              db.select('PRAGMA table_info(tasks)').map((r) => r['name']),
              isNot(contains('goal_id')),
            );
            expect(
              db
                  .select(
                    "SELECT sql FROM sqlite_master WHERE name='sync_tasks_insert'",
                  )
                  .single['sql'],
              contains('old trigger'),
            );
            expect(
              db.select('SELECT revision FROM sync_outbox').single['revision'],
              41,
            );
            expect(
              db
                  .select(
                    "SELECT value FROM sync_meta WHERE key='inflight_batch'",
                  )
                  .single['value'],
              _batch,
            );
            db.execute('DROP TABLE idx_plan_events_period');
          },
        ),
      );
      addTearDown(retry.close);
      expect((await retry.select(retry.syncOutbox).getSingle()).revision, 41);
      expect((await retry.select(retry.tasks).getSingle()).goalId, isNull);
      expect(await retry.select(retry.planEvents).get(), isEmpty);
    },
  );
}
