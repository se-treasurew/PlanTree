import 'task_color.dart';

/// A single-level attribution root. Archiving preserves the original path.
final class LongTermGoal {
  const LongTermGoal(
    this.id,
    this.title, {
    required this.createdAtUtcMs,
    required this.updatedAtUtcMs,
    this.note,
    this.color,
    this.sortOrder = 0,
    this.completedAtUtcMs,
    this.archivedAtUtcMs,
    this.deletedAtUtcMs,
  });

  final String id;
  final String title;
  final String? note;
  final TaskColor? color;
  final double sortOrder;
  final int createdAtUtcMs;
  final int updatedAtUtcMs;
  final int? completedAtUtcMs;
  final int? archivedAtUtcMs;
  final int? deletedAtUtcMs;

  bool get isDone => completedAtUtcMs != null;
  bool get isArchived => archivedAtUtcMs != null;
  bool get isDeleted => deletedAtUtcMs != null;
  bool get canAddTasks => !isDeleted && !isArchived;

  /// Two clients can share a millisecond clock value. Undo and preview
  /// validation must compare the actual contents as well.
  bool sameVersion(LongTermGoal? other) =>
      other != null &&
      id == other.id &&
      title == other.title &&
      note == other.note &&
      color == other.color &&
      sortOrder == other.sortOrder &&
      createdAtUtcMs == other.createdAtUtcMs &&
      updatedAtUtcMs == other.updatedAtUtcMs &&
      completedAtUtcMs == other.completedAtUtcMs &&
      archivedAtUtcMs == other.archivedAtUtcMs &&
      deletedAtUtcMs == other.deletedAtUtcMs;
}
