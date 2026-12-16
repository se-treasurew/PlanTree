import 'package:drift/drift.dart';

/// Device-local geometry. A single workspace database owns its canvases.
@DataClassName('CanvasBoardRow')
class CanvasBoards extends Table {
  TextColumn get boardKey => text()();
  BoolColumn get free => boolean()();
  IntColumn get revision => integer()();

  @override
  Set<Column<Object>> get primaryKey => {boardKey};

  @override
  List<String> get customConstraints => const [
    "CHECK (board_key = 'goal' OR (board_key GLOB 'time:[0-9][0-9][0-9][0-9]-[0-9][0-9]' "
        "AND substr(board_key, 6, 4) != '0000' AND substr(board_key, 11, 2) BETWEEN '01' AND '12'))",
    'CHECK (revision > 0)',
  ];
}

/// Display IDs include period buckets and history occurrences as well as
/// tasks. A cross-month ISO week has an independent row in each month.
@DataClassName('CanvasPositionRow')
class CanvasPositions extends Table {
  TextColumn get boardKey => text().references(CanvasBoards, #boardKey)();
  TextColumn get nodeId => text()();
  RealColumn get x => real()();
  RealColumn get y => real()();
  BoolColumn get locked => boolean()();

  @override
  Set<Column<Object>> get primaryKey => {boardKey, nodeId};

  @override
  List<String> get customConstraints => const [
    'CHECK (length(trim(node_id)) > 0)',
    'CHECK (x BETWEEN -10000000 AND 10000000)',
    'CHECK (y BETWEEN -10000000 AND 10000000)',
  ];
}
