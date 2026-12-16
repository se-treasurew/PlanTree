import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/account_settings_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

void main() {
  for (final int version in <int>[1, 2, 3, 4]) {
    test(
      'migrates the published v$version snapshot and retains data',
      () async {
        final AppDatabase database = await _openPublishedDatabase(version);
        final QueryRow userVersion = await database
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(userVersion.read<int>('user_version'), database.schemaVersion);
        final TaskRow child = await (database.select(
          database.tasks,
        )..where((t) => t.id.equals('child'))).getSingle();
        expect(child.parentId, 'parent');
        expect(child.notifiedAt, 3000);
        expect(child.serverVersion, 0);
        expect(child.syncDirty, 0);
        expect(child.lastModifiedBy, isNull);
        expect(child.colorKey, version == 4 ? 'red' : null);
        expect(child.goalId, isNull);
        expect(child.planRevisionId, isNull);
        expect(await database.select(database.longTermGoals).get(), isEmpty);
        expect(await database.select(database.planEvents).get(), isEmpty);
        expect(
          await database.customSelect('PRAGMA foreign_key_check').get(),
          isEmpty,
        );
        final LocalSettingsRepository settings = LocalSettingsRepository(
          database,
        );
        expect((await settings.getSettings()).weekViewEnabled, isFalse);
        expect(
          (await settings.getSettings()).timelineDragLockThresholdPercent,
          version == 1
              ? AppSettings.defaultTimelineDragLockThresholdPercent
              : 58,
        );

        await _enableSync(database);
        await LocalTaskRepository(database).updateTask(
          const UpdateTaskInput(taskId: 'child', title: 'Migrated task'),
        );
        final List<SyncOutboxRow> outbox = await _outbox(database);
        expect(outbox, hasLength(version >= 3 ? 2 : 1));
        if (version >= 3) {
          expect(
            outbox.first.payload,
            '{"id":"child","title":"Pending v3 edit"}',
          );
          expect(jsonDecode(outbox.first.fields), <String>['title']);
        }
        final SyncOutboxRow update = outbox.last;
        expect(jsonDecode(update.fields), <String>['title']);
        expect(update.baseVersion, 0);
        expect(_payload(update)['title'], 'Migrated task');
      },
    );
  }

  test(
    'captures exact task fields and ignores writes from offline or remote',
    () async {
      final AppDatabase database = AppDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final LocalTaskRepository repository = LocalTaskRepository(database);
      final TaskItem offline = await repository.createTask(
        const CreateTaskInput(
          title: 'Offline root',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      expect(await _outbox(database), isEmpty);

      await _enableSync(database);
      final TaskItem task = await repository.createTask(
        CreateTaskInput(
          title: 'Sync task',
          granularity: Granularity.day,
          periodKey: '2026-12-01',
          startMinute: 540,
          endMinute: 600,
          remindOffsetMinutes: 25,
          parentId: offline.id,
        ),
      );
      final SyncOutboxRow creation = (await _outbox(database)).single;
      expect(creation.entityId, task.id);
      expect(creation.entityType, 'task');
      expect(jsonDecode(creation.fields), isEmpty);
      expect(_payload(creation)['parent_id'], offline.id);
      expect(
        _payload(creation).keys,
        unorderedEquals(<String>[
          'id',
          'title',
          'note',
          'parent_id',
          'granularity',
          'period_key',
          'original_period_key',
          'defer_count',
          'start_minute',
          'end_minute',
          'remind_offset_minutes',
          'status',
          'sort_order',
          'created_at',
          'updated_at',
          'completed_at',
          'deleted_at',
          'color_key',
        ]),
      );
      expect(await _dirty(database, task.id), 1);

      await repository.markNotifiedIfScheduleMatches(
        taskId: task.id,
        expectedPeriodKey: task.periodKey,
        expectedStartMinute: 540,
        expectedRemindOffsetMinutes: 25,
        notifiedAtUtc: DateTime.utc(2026, 12, 1, 8, 35),
      );
      expect(await _outbox(database), hasLength(1));
      expect(
        (await repository.getById(task.id))?.updatedAtUtcMs,
        task.updatedAtUtcMs,
      );

      await database.transaction(() async {
        await database
            .into(database.syncMeta)
            .insert(
              SyncMetaCompanion.insert(key: 'applying_remote', value: '1'),
            );
        await (database.update(
          database.tasks,
        )..where((t) => t.id.equals(task.id))).write(
          const TasksCompanion(
            title: Value<String>('Remote title'),
            serverVersion: Value<int>(6),
            syncDirty: Value<int>(0),
          ),
        );
        await (database.delete(
          database.syncMeta,
        )..where((t) => t.key.equals('applying_remote'))).go();
      });
      expect(await _outbox(database), hasLength(1));
      expect(await _dirty(database, task.id), 0);

      await repository.updateTask(
        UpdateTaskInput(taskId: task.id, note: 'Local note', startMinute: 550),
      );
      final SyncOutboxRow update = (await _outbox(database)).last;
      expect(update.baseVersion, 6);
      expect(jsonDecode(update.fields), <String>['note', 'schedule']);
      expect(_payload(update)['title'], 'Remote title');
      expect(_payload(update)['start_minute'], 550);
      expect(await _dirty(database, task.id), 1);

      await expectLater(
        database.transaction(() async {
          await repository.updateTask(
            UpdateTaskInput(taskId: task.id, title: 'Rolled back'),
          );
          throw StateError('Simulated transaction failure');
        }),
        throwsStateError,
      );
      expect(await _outbox(database), hasLength(2));

      expect(await repository.softDeleteTask(offline.id), 1);
      final List<SyncOutboxRow> deletion = (await _outbox(database))
          .skip(2)
          .toList();
      expect(deletion.map((SyncOutboxRow row) => row.entityId), <String>[
        task.id,
        offline.id,
      ]);
      expect(jsonDecode(deletion[0].fields), <String>['parent_id']);
      expect(jsonDecode(deletion[1].fields), <String>['deleted_at']);
      expect(_payload(deletion[0])['parent_id'], isNull);
      expect(_payload(deletion[1])['deleted_at'], isA<int>());
    },
  );

  test('captures setting and clearing color without another field', () async {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final LocalTaskRepository tasks = LocalTaskRepository(database);
    final TaskItem task = await tasks.createTask(
      const CreateTaskInput(
        title: 'Task with color',
        granularity: Granularity.day,
        periodKey: '2026-12-07',
      ),
    );
    await _enableSync(database);

    expect(
      (await tasks.updateTask(
        UpdateTaskInput(taskId: task.id, color: TaskColor.purple),
      )).color,
      TaskColor.purple,
    );
    expect(
      (await tasks.updateTask(UpdateTaskInput(taskId: task.id, color: null)))
          .color,
      isNull,
    );
    final List<SyncOutboxRow> changes = await _outbox(database);
    expect(changes, hasLength(2));
    for (final SyncOutboxRow change in changes) {
      expect(jsonDecode(change.fields), <String>['color_key']);
    }
    expect(_payload(changes.first)['color_key'], 'purple');
    expect(_payload(changes.last)['color_key'], isNull);
  });

  test('capture uses preference groups and JSON Boolean defaults', () async {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await _enableSync(database);
    await database
        .into(database.syncMeta)
        .insert(SyncMetaCompanion.insert(key: 'prefs_version', value: '4'));
    final LocalSettingsRepository settings = LocalSettingsRepository(database);
    await settings.setViewEnabled(Granularity.day, true);
    await settings.setDesktopNoteEnabled(true);
    expect(await _outbox(database), isEmpty);

    await settings.setViewEnabled(Granularity.day, false);
    await settings.setViewEnabled(Granularity.day, false);
    await settings.setTimelineDragLockThresholdPercent(11);
    await (database.update(database.appSettingsEntries)
          ..where((t) => t.key.equals(AppSettings.keyDayViewEnabled)))
        .write(const AppSettingsEntriesCompanion(value: Value<int>(1)));
    final List<SyncOutboxRow> changes = await _outbox(database);
    expect(changes, hasLength(3));
    expect(changes[0].entityId, 'preferences');
    expect(changes[0].entityType, 'preferences');
    expect(changes[0].baseVersion, 4);
    expect(changes[0].updatedAt, greaterThan(0));
    expect(jsonDecode(changes[0].fields), <String>['views']);
    expect(_payload(changes[0]), <String, Object?>{
      'day_view_enabled': false,
      'week_view_enabled': true,
      'month_view_enabled': true,
      'year_view_enabled': true,
      'day_timeline_enabled': true,
      'timeline_drag_lock_threshold_percent': 40,
    });
    expect(jsonDecode(changes[1].fields), <String>[
      'timeline_drag_lock_threshold_percent',
    ]);
    expect(_payload(changes[1])['timeline_drag_lock_threshold_percent'], 11);
    expect(_payload(changes[2])['day_view_enabled'], true);
  });

  test('recovers when user_version was rolled back to 2 with the current schema', () async {
    final bool previousDontWarn =
        driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousDontWarn;
    });
    final Directory directory = await Directory.systemTemp.createTemp(
      'plantree_sync_idempotent_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File file = File(
      '${directory.path}${Platform.pathSeparator}downgraded.db',
    );

    // Step 1: Create a v2 database and upgrade it.
    final AppDatabase first = AppDatabase(
      NativeDatabase(file, setup: (raw) => _seedPublishedV2(raw)),
    );
    expect(
      (await first.customSelect('PRAGMA user_version').getSingle()).read<int>(
        'user_version',
      ),
      first.schemaVersion,
    );
    await LocalSettingsRepository(first).setDesktopNoteEnabled(false);
    await _enableSync(first);
    final LocalTaskRepository firstTasks = LocalTaskRepository(first);
    await firstTasks.updateTask(
      const UpdateTaskInput(taskId: 'child', color: TaskColor.green),
    );
    await first.close();

    // Step 2: Simulate opening the file in V1.0.1 (schemaVersion=2), which
    // resets PRAGMA user_version back to 2 while keeping all current columns,
    // sync tables, indexes, and triggers intact.
    final AppDatabase reopened = AppDatabase(
      NativeDatabase(
        file,
        setup: (raw) {
          raw.execute('PRAGMA user_version = 2');
        },
      ),
    );
    addTearDown(reopened.close);

    final QueryRow versionRow = await reopened
        .customSelect('PRAGMA user_version')
        .getSingle();
    expect(versionRow.read<int>('user_version'), reopened.schemaVersion);
    expect(
      await reopened.customSelect('PRAGMA foreign_key_check').get(),
      isEmpty,
    );

    // All pre-existing tasks remain intact and readable.
    final LocalTaskRepository taskRepo = LocalTaskRepository(reopened);
    final List<TaskItem> liveTasks = await taskRepo.getAllLive();
    expect(
      liveTasks.map((TaskItem t) => t.id),
      containsAll(<String>['parent', 'child']),
    );
    expect((await taskRepo.getById('child'))?.color, TaskColor.green);

    // Device settings (including desktop note toggle via AccountSettingsRepository)
    // work cleanly after recovery.
    final AppDatabase onlineDb = AppDatabase(NativeDatabase.memory());
    addTearDown(onlineDb.close);
    final AccountSettingsRepository combinedSettings =
        AccountSettingsRepository(
          LocalSettingsRepository(reopened),
          LocalSettingsRepository(onlineDb),
        );
    final AppSettings updated = await combinedSettings.setDesktopNoteEnabled(
      true,
    );
    expect(updated.desktopNoteEnabled, isTrue);
    expect((await combinedSettings.getSettings()).desktopNoteEnabled, isTrue);

    // Sync triggers remain active and record edits cleanly.
    await taskRepo.updateTask(
      const UpdateTaskInput(taskId: 'child', title: 'Recovered title'),
    );
    final List<SyncOutboxRow> rows = await _outbox(reopened);
    expect(rows, hasLength(2));
    expect(jsonDecode(rows.first.fields), ['color_key']);
    expect(_payload(rows.first)['color_key'], 'green');
    expect(jsonDecode(rows.last.fields), ['title']);
    expect(_payload(rows.last)['title'], 'Recovered title');
  });
}

void _seedPublishedV2(dynamic raw) {
  final String json = File('drift_schemas/drift_schema_v2.json')
      .readAsStringSync();
  final Map<String, Object?> snapshot =
      jsonDecode(json) as Map<String, Object?>;
  for (final Map<String, Object?> entity
      in (snapshot['fixed_sql']! as List<Object?>)
          .cast<Map<String, Object?>>()) {
    for (final Map<String, Object?> dialect
        in (entity['sql']! as List<Object?>).cast<Map<String, Object?>>()) {
      if (dialect['dialect'] == 'sqlite') {
        raw.execute(dialect['sql']! as String);
      }
    }
  }
  raw.execute('PRAGMA foreign_keys = ON');
  raw.execute('''
    INSERT INTO tasks
      (id, title, granularity, period_key, original_period_key,
       created_at, updated_at)
    VALUES ('parent', 'Legacy yearly goal', 4, '2026', '2026', 1000, 1000)
  ''');
  raw.execute('''
    INSERT INTO tasks
      (id, title, parent_id, granularity, period_key, original_period_key,
       start_minute, end_minute, remind_offset_minutes, notified_at,
       created_at, updated_at)
    VALUES ('child', 'Legacy appointment', 'parent', 1,
            '2026-12-01', '2026-12-01', 540, 600, 15, 3000, 2000, 2000)
  ''');
  raw.execute("INSERT INTO app_settings VALUES ('week_view_enabled', 0)");
  raw.execute('PRAGMA user_version = 2');
}

Future<AppDatabase> _openPublishedDatabase(int version) async {
  final String json = await File('drift_schemas/drift_schema_v$version.json')
      .readAsString();
  final Map<String, Object?> snapshot =
      jsonDecode(json) as Map<String, Object?>;
  final List<String> statements = <String>[
    for (final Map<String, Object?> entity
        in (snapshot['fixed_sql']! as List<Object?>)
            .cast<Map<String, Object?>>())
      for (final Map<String, Object?> dialect
          in (entity['sql']! as List<Object?>).cast<Map<String, Object?>>())
        if (dialect['dialect'] == 'sqlite') dialect['sql']! as String,
  ];
  final Directory directory = await Directory.systemTemp.createTemp(
    'plantree_sync_migration_',
  );
  addTearDown(() => directory.delete(recursive: true));
  final File file = File('${directory.path}${Platform.pathSeparator}legacy.db');
  final AppDatabase database = AppDatabase(
    NativeDatabase(
      file,
      setup: (raw) {
        raw.execute('PRAGMA foreign_keys = ON');
        for (final String sql in statements) {
          raw.execute(sql);
        }
        raw.execute('''
        INSERT INTO tasks
          (id, title, granularity, period_key, original_period_key,
           created_at, updated_at)
        VALUES ('parent', 'Legacy yearly goal', 4, '2026', '2026', 1000, 1000)
      ''');
        raw.execute('''
        INSERT INTO tasks
          (id, title, parent_id, granularity, period_key, original_period_key,
           start_minute, end_minute, remind_offset_minutes, notified_at,
           created_at, updated_at)
        VALUES ('child', 'Legacy appointment', 'parent', 1,
                '2026-12-01', '2026-12-01', 540, 600, 15, 3000, 2000, 2000)
      ''');
        raw.execute("INSERT INTO app_settings VALUES ('week_view_enabled', 0)");
        if (version >= 2) {
          raw.execute(
            "INSERT INTO app_settings VALUES ('timeline_drag_lock_threshold_percent', 58)",
          );
        }
        if (version == 4) {
          raw.execute("UPDATE tasks SET color_key='red' WHERE id='child'");
        }
        if (version >= 3) {
          raw.execute('''
          INSERT INTO sync_outbox
            (entity_type, entity_id, base_version, payload, fields, updated_at)
          VALUES ('task', 'child', 0, '{"id":"child","title":"Pending v3 edit"}',
                  '["title"]', 3000)
        ''');
        }
        raw.execute('PRAGMA user_version = $version');
      },
    ),
  );
  addTearDown(database.close);
  return database;
}

Future<void> _enableSync(AppDatabase database) async {
  await database
      .into(database.syncMeta)
      .insert(SyncMetaCompanion.insert(key: 'account_id', value: 'account-a'));
}

Future<List<SyncOutboxRow>> _outbox(AppDatabase database) => (database.select(
  database.syncOutbox,
)..orderBy([(t) => OrderingTerm.asc(t.revision)])).get();

Map<String, Object?> _payload(SyncOutboxRow row) =>
    jsonDecode(row.payload) as Map<String, Object?>;

Future<int> _dirty(AppDatabase database, String id) async {
  final TaskRow task = await (database.select(
    database.tasks,
  )..where((t) => t.id.equals(id))).getSingle();
  return task.syncDirty;
}
