import 'package:drift/drift.dart';

import 'long_term_goals_table.dart';

/// SQLite `tasks` table, introduced in schema V1.
///
/// All timestamps are stored as UTC millisecond `INTEGER` values and converted
/// at the repository boundary. Self-referencing `parent_id` intentionally omits
/// `ON DELETE CASCADE` so parent deletion is explicitly handled in a single
/// transaction.
@DataClassName('TaskRow')
@TableIndex(
  name: 'idx_tasks_granularity_period',
  columns: <Symbol>{#deletedAt, #granularity, #periodKey, #sortOrder},
)
@TableIndex(name: 'idx_tasks_parent_id', columns: <Symbol>{#parentId})
@TableIndex(name: 'idx_tasks_goal_id', columns: <Symbol>{#goalId})
@TableIndex(
  name: 'idx_tasks_reminder_scan',
  columns: <Symbol>{#deletedAt, #granularity, #status, #notifiedAt, #periodKey},
)
class Tasks extends Table {
  @override
  String get tableName => 'tasks';

  TextColumn get id => text()();

  TextColumn get title => text()();

  TextColumn get note => text().nullable()();

  TextColumn get parentId =>
      text().named('parent_id').nullable().references(Tasks, #id)();

  IntColumn get granularity => integer()();

  TextColumn get periodKey => text().named('period_key')();

  TextColumn get originalPeriodKey => text().named('original_period_key')();

  IntColumn get deferCount =>
      integer().named('defer_count').withDefault(const Constant<int>(0))();

  IntColumn get startMinute => integer().named('start_minute').nullable()();

  IntColumn get endMinute => integer().named('end_minute').nullable()();

  IntColumn get remindOffsetMinutes =>
      integer().named('remind_offset_minutes').nullable()();

  IntColumn get notifiedAt => integer().named('notified_at').nullable()();

  IntColumn get status => integer().withDefault(const Constant<int>(0))();

  RealColumn get sortOrder =>
      real().named('sort_order').withDefault(const Constant<double>(0.0))();

  IntColumn get createdAt => integer().named('created_at')();

  IntColumn get updatedAt => integer().named('updated_at')();

  IntColumn get completedAt => integer().named('completed_at').nullable()();

  IntColumn get deletedAt => integer().named('deleted_at').nullable()();

  // Drift resolves self-references in check expressions during generation.
  IntColumn get serverVersion => integer()
      .named('server_version')
      .withDefault(const Constant<int>(0))
      // ignore: recursive_getters
      .check(serverVersion.isBiggerOrEqualValue(0))();

  IntColumn get syncDirty => integer()
      .named('sync_dirty')
      .withDefault(const Constant<int>(0))
      // ignore: recursive_getters
      .check(syncDirty.isIn(const <int>[0, 1]))();

  TextColumn get lastModifiedBy =>
      text().named('last_modified_by').nullable()();

  TextColumn get colorKey => text()
      .named('color_key')
      .nullable()
      .check(
        // ignore: recursive_getters
        colorKey.isIn(const <String>[
          'red',
          'orange',
          'yellow',
          'green',
          'blue',
          'purple',
        ]),
      )();

  TextColumn get goalId => text()
      .nullable()
      .references(LongTermGoals, #id)
      // ignore: recursive_getters
      .check(goalId.isNull() | parentId.isNull())();

  TextColumn get planRevisionId => text().nullable()();

  IntColumn get archivedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<String> get customConstraints => const <String>[
    'CHECK (length(trim(title)) > 0)',
    'CHECK (parent_id IS NULL OR parent_id != id)',
    'CHECK (granularity IN (1, 2, 3, 4))',
    'CHECK (length(trim(period_key)) > 0)',
    'CHECK (length(trim(original_period_key)) > 0)',
    'CHECK (defer_count >= 0)',
    'CHECK ((start_minute IS NULL AND end_minute IS NULL) OR '
        '(granularity = 1 AND start_minute IS NOT NULL AND '
        'end_minute IS NOT NULL AND start_minute >= 0 AND '
        'start_minute <= 1439 AND end_minute >= 1 AND '
        'end_minute <= 1440 AND end_minute > start_minute))',
    'CHECK (remind_offset_minutes IS NULL OR '
        '(granularity = 1 AND start_minute IS NOT NULL AND '
        'end_minute IS NOT NULL AND remind_offset_minutes >= 0))',
    'CHECK (status IN (0, 1, 2))',
    'CHECK ((status = 1 AND completed_at IS NOT NULL) OR '
        '(status != 1 AND completed_at IS NULL))',
  ];
}
