import 'package:drift/drift.dart';

import 'tasks_table.dart';

/// A V2 row has no provable event chain. Migration never inserts events.
/// The current revision is checked against the chain when importing a backup.
@DataClassName('PlanEventRow')
@TableIndex(name: 'idx_plan_events_task', columns: {#taskId, #occurredAt, #id})
@TableIndex(name: 'idx_plan_events_period', columns: {#fromPeriod, #taskId})
@TableIndex(
  name: 'idx_plan_events_operation',
  columns: {#operationId, #taskId},
  unique: true,
)
class PlanEvents extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text().references(Tasks, #id)();
  TextColumn get previousId => text().nullable().references(PlanEvents, #id)();
  TextColumn get action => text()();
  IntColumn get occurredAt => integer()();
  TextColumn get localDay => text()();
  TextColumn get title => text()();
  TextColumn get parentPath => text()();
  TextColumn get fromPeriod => text()();
  TextColumn get toPeriod => text()();
  TextColumn get beforeSchedule => text()();
  TextColumn get afterSchedule => text()();
  IntColumn get beforeStatus => integer()();
  IntColumn get afterStatus => integer()();

  // Nullable to preserve P2 imports exactly. The path and title above describe
  // the original occurrence even when a single edit changes several fields.
  TextColumn get operationId => text().nullable()();
  TextColumn get afterTitle => text().nullable()();
  TextColumn get afterParentPath => text().nullable()();
  IntColumn get beforeArchivedAt => integer().nullable()();
  IntColumn get afterArchivedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
    'CHECK (length(trim(title)) > 0)',
    'CHECK (previous_id IS NULL OR previous_id != id)',
    "CHECK (json_valid(parent_path) AND json_type(parent_path) = 'array')",
    'CHECK (json_valid(before_schedule) AND json_valid(after_schedule))',
    'CHECK (before_status IN (0,1,2) AND after_status IN (0,1,2))',
  ];
}

/// Local idempotency receipts. Undo appends a new batch, never edits the first.
/// Device-specific receipts, like the outbox, are not restored from backups.
@DataClassName('PlanningBatchRow')
class PlanningBatches extends Table {
  TextColumn get id => text()();
  TextColumn get rootKey => text()();
  TextColumn get action => text()();
  IntColumn get occurredAt => integer()();
  TextColumn get undoOf =>
      text().nullable().unique().references(PlanningBatches, #id)();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
