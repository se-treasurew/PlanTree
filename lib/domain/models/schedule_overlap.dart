import 'task_item.dart';

/// The exact schedule and occupied intervals shown in an overlap confirmation.
class ScheduleOverlapApproval {
  ScheduleOverlapApproval._(ScheduleOverlapException overlap)
    : _periodKey = overlap.periodKey,
      _startMinute = overlap.startMinute,
      _endMinute = overlap.endMinute,
      _conflicts = Set.unmodifiable(overlap.conflicts.map(_slot));

  final String _periodKey;
  final int _startMinute;
  final int _endMinute;
  final Set<({String id, int? start, int? end})> _conflicts;

  bool matchesSchedule(TaskItem candidate) =>
      candidate.periodKey == _periodKey &&
      candidate.startMinute == _startMinute &&
      candidate.endMinute == _endMinute;

  bool includesConflicts(Iterable<TaskItem> conflicts) =>
      _conflicts.containsAll(conflicts.map(_slot));

  static ({String id, int? start, int? end}) _slot(TaskItem task) =>
      (id: task.id, start: task.startMinute, end: task.endMinute);
}

/// An interactive attempt to write a schedule with unconfirmed overlaps.
class ScheduleOverlapException implements Exception {
  ScheduleOverlapException({
    required this.periodKey,
    required this.startMinute,
    required this.endMinute,
    required List<TaskItem> conflicts,
  }) : conflicts = List<TaskItem>.unmodifiable(conflicts);

  final String periodKey;
  final int startMinute;
  final int endMinute;
  final List<TaskItem> conflicts;

  ScheduleOverlapApproval get approval => ScheduleOverlapApproval._(this);
}
