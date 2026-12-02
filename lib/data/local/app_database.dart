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
  int get schemaVersion => 3;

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
        await migrator.addColumn(tasks, tasks.serverVersion);
        await migrator.addColumn(tasks, tasks.syncDirty);
        await migrator.addColumn(tasks, tasks.lastModifiedBy);
        await migrator.createTable(syncMeta);
        await migrator.createTable(syncOutbox);
        await migrator.createTable(syncConflicts);
        await migrator.createTable(syncShadows);
        await migrator.createIndex(idxSyncOutboxEntity);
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
}
