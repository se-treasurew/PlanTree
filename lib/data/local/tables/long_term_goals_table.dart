import 'package:drift/drift.dart';

@DataClassName('LongTermGoalRow')
class LongTermGoals extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get note => text().nullable()();
  TextColumn get colorKey => text().nullable()();
  RealColumn get sortOrder => real().withDefault(const Constant(0.0))();
  IntColumn get status => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get completedAt => integer().nullable()();
  IntColumn get archivedAt => integer().nullable()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
    'CHECK (length(trim(title)) > 0)',
    "CHECK (color_key IN ('red','orange','yellow','green','blue','purple'))",
    'CHECK ((status = 0 AND completed_at IS NULL) OR '
        '(status = 1 AND completed_at IS NOT NULL))',
  ];
}
