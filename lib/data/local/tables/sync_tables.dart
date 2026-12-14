import 'package:drift/drift.dart';

@DataClassName('SyncMetaRow')
class SyncMeta extends Table {
  @override
  String get tableName => 'sync_meta';

  TextColumn get key => text()();

  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};
}

/// Durable local revisions, ordered by the transaction's actual writes.
@DataClassName('SyncOutboxRow')
@TableIndex(
  name: 'idx_sync_outbox_entity',
  columns: <Symbol>{#entityType, #entityId, #revision},
)
class SyncOutbox extends Table {
  @override
  String get tableName => 'sync_outbox';

  IntColumn get revision => integer().autoIncrement()();

  TextColumn get entityType => text()();

  TextColumn get entityId => text()();

  IntColumn get baseVersion => integer()();

  TextColumn get payload => text()();

  TextColumn get fields => text()();

  IntColumn get updatedAt => integer()();

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (entity_type IN ('task', 'preferences', 'goal', 'plan_event'))",
    'CHECK (base_version >= 0)',
    'CHECK (json_valid(payload))',
    'CHECK (json_valid(fields))',
  ];
}

/// Conflict records are retained even if a baselining operation removes tasks.
@DataClassName('SyncConflictRow')
class SyncConflicts extends Table {
  TextColumn get id => text()();

  TextColumn get taskId => text().nullable()();

  TextColumn get fieldName => text()();

  TextColumn get localValue => text().nullable()();

  TextColumn get remoteValue => text().nullable()();

  IntColumn get createdAt => integer()();

  IntColumn get resolvedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Server snapshots kept independently from optimistic local task edits.
@DataClassName('SyncShadowRow')
class SyncShadows extends Table {
  TextColumn get entityType => text()();

  TextColumn get entityId => text()();

  TextColumn get payload => text()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{entityType, entityId};

  @override
  List<String> get customConstraints => const <String>[
    "CHECK (entity_type IN ('task', 'preferences', 'goal', 'plan_event'))",
    'CHECK (json_valid(payload))',
  ];
}
