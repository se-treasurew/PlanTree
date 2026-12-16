import '../models/canvas_board.dart';

/// Local view preferences, scoped to the current workspace database.
abstract interface class CanvasLayoutRepository {
  Future<CanvasBoard> load(String key);

  /// Compare the board revision and commit the whole gesture, or reject it.
  /// Off-screen, folded, and filtered nodes retain their last positions.
  Future<CanvasBoard> save(
    CanvasBoard before, {
    required bool free,
    Map<String, CanvasPlacement> updates = const {},
  });
}
