import '../../domain/models/canvas_board.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/repositories/canvas_layout_repository.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';

/// Geometry never goes through planningWrite or the task outbox.
class LocalCanvasLayoutRepository implements CanvasLayoutRepository {
  LocalCanvasLayoutRepository(this._db);
  final AppDatabase _db;

  Future<CanvasBoardRow?> _header(String key) => (_db.select(
    _db.canvasBoards,
  )..where((b) => b.boardKey.equals(key))).getSingleOrNull();

  @override
  Future<CanvasBoard> load(String key) => _db.transaction(() async {
    await requirePlanningScope(_db);
    final row = await _header(key);
    if (row == null) return CanvasBoard(key: key);
    final positions = await (_db.select(
      _db.canvasPositions,
    )..where((p) => p.boardKey.equals(key))).get();
    return CanvasBoard(
      key: key,
      free: row.free,
      revision: row.revision,
      positions: {
        for (final p in positions) p.nodeId: (x: p.x, y: p.y, locked: p.locked),
      },
    );
  });

  @override
  Future<CanvasBoard> save(
    CanvasBoard before, {
    required bool free,
    Map<String, CanvasPlacement> updates = const {},
  }) {
    final next = before.changed(free: free, updates: updates);
    final rows = [
      for (final entry in updates.entries)
        CanvasPositionsCompanion.insert(
          boardKey: next.key,
          nodeId: entry.key,
          x: entry.value.x,
          y: entry.value.y,
          locked: entry.value.locked,
        ),
    ];
    return _db.transaction(() async {
      await requirePlanningScope(_db);
      final row = await _header(before.key);
      if ((row?.revision ?? 0) != before.revision) {
        throw const DomainValidationException('布局已在其他窗口更改，请重新载入后再试。');
      }
      await _db
          .into(_db.canvasBoards)
          .insertOnConflictUpdate(
            CanvasBoardsCompanion.insert(
              boardKey: next.key,
              free: next.free,
              revision: next.revision,
            ),
          );
      await _db.batch(
        (batch) => batch.insertAllOnConflictUpdate(_db.canvasPositions, rows),
      );
      return next;
    });
  }
}
