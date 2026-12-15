import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/planning_backup_service.dart';

void main() {
  test('v5 to v6 keeps imported events, local notifications and provable history only', () async {
    final json = jsonDecode(
      await File('drift_schemas/drift_schema_v5.json').readAsString(),
    ) as Map<String, dynamic>;
    final dir = await Directory.systemTemp.createTemp('plantree_v5_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.db');
    var db = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          for (final entity
              in (json['fixed_sql'] as List<Object?>)
                  .cast<Map<String, dynamic>>()) {
            for (final item
                in (entity['sql'] as List<Object?>)
                    .cast<Map<String, dynamic>>()) {
              if (item['dialect'] == 'sqlite') {
                raw.execute(item['sql'] as String);
              }
            }
          }
          raw.execute("INSERT INTO sync_meta VALUES('planning_local','1')");
          raw.execute(
            """INSERT INTO tasks
        (id,title,granularity,period_key,original_period_key,created_at,updated_at,
        plan_revision_id,defer_count,notified_at,start_minute,end_minute,remind_offset_minutes)
        VALUES ('a','原任务',1,'2026-12-14','2026-12-10',1,2,'r',2,2,540,600,10),
               ('b','旧记录',1,'2026-12-15','2026-12-10',1,2,NULL,4,NULL,NULL,NULL,NULL)""",
          );
          raw.execute(
            """INSERT INTO plan_events
        (id,task_id,previous_id,action,occurred_at,local_day,title,parent_path,from_period,to_period,
        before_schedule,after_schedule,before_status,after_status)
        VALUES('r','a',NULL,'defer',1,'2026-12-14','旧标题','["实验"]','2026-12-11','2026-12-14',
        '{}','{"start_minute":540,"end_minute":600,"remind_offset_minutes":10}',0,0)""",
          );
          raw.execute('PRAGMA user_version=5');
        },
      ),
    );
    try {
      for (var i = 0; i < 2; i++) {
        final repo = LocalPlanningRepository(db);
        final data = await repo.load();
        expect(data.tasks['a']!.notifiedAtUtcMs, 2);
        expect(data.tasks['b']!.isArchived, isFalse);
        expect(data.history.single.title, '旧标题');
        expect(data.history.single.path, ['实验']);
        expect(data.history.single.wasOverdue, isTrue);
        expect(data.events.single.operationId, isNull);
        expect(data.recordsFor('b'), isEmpty);
        expect(await db.select(db.syncOutbox).get(), isEmpty);
        expect(
          await db.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        if (i == 0) {
          await db.close();
          db = AppDatabase(
            NativeDatabase(
              file,
              setup: (raw) => raw.execute('PRAGMA user_version=5'),
            ),
          );
        }
      }
      final tasks = LocalTaskRepository(db);
      await tasks.setTaskStatus(taskId: 'a', status: TaskStatus.done);
      final exported = await LocalPlanningRepository(db).exportBackup();
      final parsed = const PlanningBackupService().parse(exported);
      expect(parsed.events.last.previousId, 'r');
      expect(parsed.events.last.operationId, isNotNull);
      expect(parsed.events, hasLength(2));
      expect(parsed.tasks.singleWhere((t) => t.id == 'b').deferCount, 4);
    } finally {
      await db.close();
    }
  });
}
