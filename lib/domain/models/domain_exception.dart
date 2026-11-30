/// Base class for typed PlanTree domain rule violations.
sealed class DomainException implements Exception {
  const DomainException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Raised when task fields violate invariants (empty title, invalid schedule,
/// invalid period_key format, negative defer count, etc.).
final class DomainValidationException extends DomainException {
  const DomainValidationException(super.message);
}

/// Raised when attaching a parent violates existence, soft-delete, or strict
/// granularity partial order (`parent.granularity > child.granularity`).
final class InvalidParentRelationException extends DomainException {
  const InvalidParentRelationException(super.message);
}

/// Raised when deferring to a non-later period or mutating immutable
/// granularity.
final class InvalidPeriodTransitionException extends DomainException {
  const InvalidPeriodTransitionException(super.message);
}

/// Raised when attempting to disable the final remaining enabled time-scale
/// view (at least one of DAY/WEEK/MONTH/YEAR must stay enabled).
final class LastVisibleViewException extends DomainException {
  const LastVisibleViewException([
    super.message = '至少需要保留一个时间尺度视图处于开启状态。',
  ]);
}

/// Raised when a referenced task ID does not exist (or is soft-deleted where a
/// live task is required).
final class TaskNotFoundException extends DomainException {
  const TaskNotFoundException(this.taskId)
      : super('未找到指定任务：$taskId');

  final String taskId;
}

/// Raised when attempting JSON backup restore against a non-empty `tasks`
/// table (including tables that only contain soft-deleted records).
final class RestoreNotAllowedException extends DomainException {
  const RestoreNotAllowedException([
    super.message = '仅允许在任务库完全为空（含软删除记录）时执行恢复。',
  ]);
}

/// Raised when a JSON backup payload fails version, schema, or relation checks.
final class BackupValidationException extends DomainException {
  const BackupValidationException(super.message);
}
