import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/app_settings_table.dart';
import 'tables/canvas_tables.dart';
import 'tables/long_term_goals_table.dart';
import 'tables/plan_events_table.dart';
import 'tables/sync_capture.dart';
import 'tables/sync_tables.dart';
import 'tables/tasks_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: <Type>[
    LongTermGoals,
    Tasks,
    PlanEvents,
    PlanningBatches,
    AppSettingsEntries,
    SyncMeta,
    SyncOutbox,
    SyncConflicts,
    SyncShadows,
    CanvasBoards,
    CanvasPositions,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  AppDatabase.defaults({String name = 'plantree', DriftNativeOptions? native})
    : super(driftDatabase(name: name, native: native));

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) => transaction(() async {
      await migrator.createAll();
      await installSyncCapture(this);
    }),
    onUpgrade: (Migrator migrator, int from, int to) => transaction(() async {
      await dropSyncCapture(this);
      if (from < 2) {
        // Schema v1 enforced `CHECK (value IN (0, 1))` on `app_settings`.
        // Rebuild only `app_settings` to relax the constraint to
        // `CHECK (value >= 0)` while preserving every existing row intact.
        await customStatement('DROP TABLE IF EXISTS app_settings_v2');
        await customStatement(
          'CREATE TABLE app_settings_v2 ('
          'key TEXT NOT NULL PRIMARY KEY, '
          'value INTEGER NOT NULL, '
          'CHECK (value >= 0)'
          ')',
        );
        await customStatement(
          'INSERT INTO app_settings_v2 (key, value) '
          'SELECT key, value FROM app_settings',
        );
        await customStatement('DROP TABLE app_settings');
        await customStatement(
          'ALTER TABLE app_settings_v2 RENAME TO app_settings',
        );
      }
      if (from < 3) {
        // Make v2 -> v3 strictly idempotent so databases whose `user_version`
        // was rolled back to 2 by a V1.0.x launch while retaining V3 schema
        // objects upgrade cleanly without losing tasks or breaking device
        // settings (e.g., desktop note toggles).
        final Set<String> taskColumns = await _tableColumns('tasks');
        if (!taskColumns.contains('server_version')) {
          await migrator.addColumn(tasks, tasks.serverVersion);
        }
        if (!taskColumns.contains('sync_dirty')) {
          await migrator.addColumn(tasks, tasks.syncDirty);
        }
        if (!taskColumns.contains('last_modified_by')) {
          await migrator.addColumn(tasks, tasks.lastModifiedBy);
        }

        final Set<String> existingTables = await _schemaObjects('table');
        if (!existingTables.contains('sync_meta')) {
          await migrator.createTable(syncMeta);
        }
        if (!existingTables.contains('sync_outbox')) {
          await migrator.createTable(syncOutbox);
        }
        if (!existingTables.contains('sync_conflicts')) {
          await migrator.createTable(syncConflicts);
        }
        if (!existingTables.contains('sync_shadows')) {
          await migrator.createTable(syncShadows);
        }
      }
      if (from < 4) {
        if (!(await _tableColumns('tasks')).contains('color_key')) {
          await migrator.addColumn(tasks, tasks.colorKey);
        }
      }
      if (from < 5) await _migratePlanning(migrator);
      if (from < 6) await _migrateHistory(migrator);
      if (from < 7) {
        final tables = await _schemaObjects('table');
        if (!tables.contains('canvas_boards')) {
          await migrator.createTable(canvasBoards);
        }
        if (!tables.contains('canvas_positions')) {
          await migrator.createTable(canvasPositions);
        }
      }
      await installSyncCapture(this);
      if ((await customSelect('PRAGMA foreign_key_check').get()).isNotEmpty) {
        throw StateError('迁移后发现无效的关联，已回滚。');
      }
    }),
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA synchronous = NORMAL');
      await customStatement('PRAGMA busy_timeout = 3000');
    },
  );

  Future<void> _migratePlanning(Migrator migrator) async {
    final tables = await _schemaObjects('table');
    if (!tables.contains('long_term_goals')) {
      await migrator.createTable(longTermGoals);
    }
    final columns = await _tableColumns('tasks');
    if (!columns.contains('goal_id')) {
      await migrator.addColumn(tasks, tasks.goalId);
    }
    if (!columns.contains('plan_revision_id')) {
      await migrator.addColumn(tasks, tasks.planRevisionId);
    }
    if (!tables.contains('plan_events')) {
      await migrator.createTable(planEvents);
    }

    // Rebuild only the tables whose old entity CHECK excludes planning rows.
    // Capture triggers stay off throughout, including SQLite's ALTER RENAME.
    for (final table in <TableInfo<Table, Object>>[syncOutbox, syncShadows]) {
      final name = table.actualTableName;
      final schema = await customSelect(
        "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?",
        variables: [Variable.withString(name)],
      ).getSingle();
      final sql = schema.read<String>('sql');
      if (sql.contains("'goal'") && sql.contains("'plan_event'")) continue;
      final isQueue = name == 'sync_outbox';
      final oldSeq = isQueue
          ? (await customSelect(
              "SELECT seq FROM sqlite_sequence WHERE name = 'sync_outbox'",
            ).getSingleOrNull())?.read<int>('seq')
          : null;
      final fields = isQueue
          ? 'revision, entity_type, entity_id, base_version, payload, fields, updated_at'
          : 'entity_type, entity_id, payload';
      await customStatement('ALTER TABLE $name RENAME TO ${name}_v4');
      await migrator.createTable(table);
      await customStatement(
        'INSERT INTO $name ($fields) SELECT $fields FROM ${name}_v4',
      );
      await customStatement('DROP TABLE ${name}_v4');
      // Acknowledged revisions may exceed every row still in the queue.
      if (oldSeq != null) {
        await customStatement(
          "INSERT INTO sqlite_sequence(name, seq) SELECT 'sync_outbox', ? "
          "WHERE NOT EXISTS (SELECT 1 FROM sqlite_sequence WHERE name='sync_outbox')",
          [oldSeq],
        );
        await customStatement(
          "UPDATE sqlite_sequence SET seq = MAX(seq, ?) WHERE name='sync_outbox'",
          [oldSeq],
        );
      }
    }
    final indexes = await _schemaObjects('index');
    for (final index in [
      idxSyncOutboxEntity,
      idxTasksGoalId,
      idxPlanEventsTask,
      idxPlanEventsPeriod,
    ]) {
      if (!indexes.contains(index.entityName)) {
        await migrator.createIndex(index);
      }
    }
  }

  Future<void> _migrateHistory(Migrator migrator) async {
    if (!(await _tableColumns('tasks')).contains('archived_at')) {
      await migrator.addColumn(tasks, tasks.archivedAt);
    }
    final columns = await _tableColumns('plan_events');
    for (final column in [
      planEvents.operationId,
      planEvents.afterTitle,
      planEvents.afterParentPath,
      planEvents.beforeArchivedAt,
      planEvents.afterArchivedAt,
    ]) {
      if (!columns.contains(column.name)) {
        await migrator.addColumn(planEvents, column);
      }
    }
    if (!(await _schemaObjects('index'))
        .contains(idxPlanEventsOperation.entityName)) {
      await migrator.createIndex(idxPlanEventsOperation);
    }
    if (!(await _schemaObjects('table')).contains('planning_batches')) {
      await migrator.createTable(planningBatches);
    }
  }

  Future<Set<String>> _tableColumns(String tableName) async {
    final List<QueryRow> rows = await customSelect(
      'PRAGMA table_info($tableName)',
    ).get();
    return rows.map((QueryRow row) => row.read<String>('name')).toSet();
  }

  Future<Set<String>> _schemaObjects(String type) async {
    final List<QueryRow> rows = await customSelect(
      'SELECT name FROM sqlite_master WHERE type = ?',
      variables: <Variable<Object>>[Variable.withString(type)],
    ).get();
    return rows.map((QueryRow row) => row.read<String>('name')).toSet();
  }
}
