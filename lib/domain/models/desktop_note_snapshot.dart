import 'task_status.dart';

/// Compact immutable projection of a single today (`DAY`) task sent over the
/// in-process bridge from the main engine to the Desktop Today Note window.
class DesktopNoteTaskEntry {
  const DesktopNoteTaskEntry({
    required this.id,
    required this.title,
    required this.status,
    required this.deferCount,
    this.startMinute,
    this.endMinute,
    this.parentTitle,
  });

  final String id;
  final String title;
  final TaskStatus status;
  final int deferCount;
  final int? startMinute;
  final int? endMinute;
  final String? parentTitle;

  bool get isScheduled => startMinute != null && endMinute != null;
  bool get isDone => status == TaskStatus.done;
  bool get isCancelled => status == TaskStatus.cancelled;

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'status': status.dbValue,
      'deferCount': deferCount,
      'startMinute': startMinute,
      'endMinute': endMinute,
      'parentTitle': parentTitle,
    };
  }

  factory DesktopNoteTaskEntry.fromMap(Map<Object?, Object?> raw) {
    return DesktopNoteTaskEntry(
      id: (raw['id'] as String?) ?? '',
      title: (raw['title'] as String?) ?? '',
      status: TaskStatus.fromDbValue((raw['status'] as num?)?.toInt() ?? 0),
      deferCount: (raw['deferCount'] as num?)?.toInt() ?? 0,
      startMinute: (raw['startMinute'] as num?)?.toInt(),
      endMinute: (raw['endMinute'] as num?)?.toInt(),
      parentTitle: raw['parentTitle'] as String?,
    );
  }
}

/// Complete immutable state snapshot rendered by the Desktop Today Note.
class DesktopNoteSnapshot {
  const DesktopNoteSnapshot({
    required this.todayKey,
    required this.dateLabel,
    required this.weekdayLabel,
    required this.tasks,
    required this.overdueCount,
    required this.alwaysOnTop,
    required this.locked,
    required this.opacityPercent,
  });

  static const DesktopNoteSnapshot empty = DesktopNoteSnapshot(
    todayKey: '',
    dateLabel: '今日',
    weekdayLabel: '',
    tasks: <DesktopNoteTaskEntry>[],
    overdueCount: 0,
    alwaysOnTop: false,
    locked: false,
    opacityPercent: 96,
  );

  final String todayKey;
  final String dateLabel;
  final String weekdayLabel;
  final List<DesktopNoteTaskEntry> tasks;
  final int overdueCount;
  final bool alwaysOnTop;
  final bool locked;
  final int opacityPercent;

  List<DesktopNoteTaskEntry> get scheduledTasks =>
      tasks.where((DesktopNoteTaskEntry t) => t.isScheduled).toList();

  List<DesktopNoteTaskEntry> get unscheduledTasks =>
      tasks.where((DesktopNoteTaskEntry t) => !t.isScheduled).toList();

  int get doneCount =>
      tasks.where((DesktopNoteTaskEntry t) => t.isDone).length;

  int get activeTotalCount =>
      tasks.where((DesktopNoteTaskEntry t) => !t.isCancelled).length;

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'todayKey': todayKey,
      'dateLabel': dateLabel,
      'weekdayLabel': weekdayLabel,
      'tasks': tasks.map((DesktopNoteTaskEntry t) => t.toMap()).toList(),
      'overdueCount': overdueCount,
      'alwaysOnTop': alwaysOnTop,
      'locked': locked,
      'opacityPercent': opacityPercent,
    };
  }

  factory DesktopNoteSnapshot.fromMap(Map<Object?, Object?> raw) {
    final List<Object?> rawTasks =
        (raw['tasks'] as List<Object?>?) ?? const <Object?>[];
    final List<DesktopNoteTaskEntry> parsedTasks = <DesktopNoteTaskEntry>[
      for (final Object? item in rawTasks)
        if (item is Map<Object?, Object?>) DesktopNoteTaskEntry.fromMap(item),
    ];

    return DesktopNoteSnapshot(
      todayKey: (raw['todayKey'] as String?) ?? '',
      dateLabel: (raw['dateLabel'] as String?) ?? '今日',
      weekdayLabel: (raw['weekdayLabel'] as String?) ?? '',
      tasks: List<DesktopNoteTaskEntry>.unmodifiable(parsedTasks),
      overdueCount: (raw['overdueCount'] as num?)?.toInt() ?? 0,
      alwaysOnTop: (raw['alwaysOnTop'] as bool?) ?? false,
      locked: (raw['locked'] as bool?) ?? false,
      opacityPercent: (raw['opacityPercent'] as num?)?.toInt() ?? 96,
    );
  }
}
