/// Lifecycle state of a task (`0 = TODO`, `1 = DONE`, `2 = CANCELLED`).
enum TaskStatus {
  todo(0, '待办'),
  done(1, '已完成'),
  cancelled(2, '已取消');

  const TaskStatus(this.dbValue, this.label);

  final int dbValue;
  final String label;

  static TaskStatus fromDbValue(int value) {
    return switch (value) {
      0 => TaskStatus.todo,
      1 => TaskStatus.done,
      2 => TaskStatus.cancelled,
      _ => throw ArgumentError.value(
          value,
          'value',
          'Unknown task status DB value (expected 0..2).',
        ),
    };
  }

  static TaskStatus? tryFromDbValue(int value) {
    return switch (value) {
      0 => TaskStatus.todo,
      1 => TaskStatus.done,
      2 => TaskStatus.cancelled,
      _ => null,
    };
  }
}
