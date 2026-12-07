import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables/app_settings_table.dart';
import 'tables/sync_capture.dart';
import 'tables/sync_tables.dart';
import 'tables/tasks_table.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: <Type>[
    Tasks,
    AppSettingsEntries,
    SyncMeta,
    SyncOutbox,
    SyncConflicts,
    SyncShadows,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  AppDatabase.defaults({String name = 'plantree', DriftNativeOptions? native})
    : super(driftDatabase(name: name, native: native));

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) => transaction(() async {
      await migrator.createAll();
      await installSyncCapture(this);
    }),
    onUpgrade: (Migrator migrator, int from, int to) => transaction(() async {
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

        final Set<String> existingIndexes = await _schemaObjects('index');
        if (!existingIndexes.contains('idx_sync_outbox_entity')) {
          await migrator.createIndex(idxSyncOutboxEntity);
        }
      }
      if (from < 4) {
        if (!(await _tableColumns('tasks')).contains('color_key')) {
          await migrator.addColumn(tasks, tasks.colorKey);
        }
        await installSyncCapture(this);
      }
    }),
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA synchronous = NORMAL');
      await customStatement('PRAGMA busy_timeout = 3000');
    },
  );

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
