import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/period_calendar_service.dart';

TaskItem _task(
  String id,
  String key, {
  Granularity scale = Granularity.day,
  int? start,
  double order = 0,
  int created = 1,
  TaskStatus status = TaskStatus.todo,
}) => TaskItem(
  id: id,
  title: id,
  granularity: scale,
  periodKey: key,
  originalPeriodKey: key,
  startMinute: start,
  endMinute: start == null ? null : start + 15,
  status: status,
  sortOrder: order,
  createdAtUtcMs: created,
  updatedAtUtcMs: created,
);

void main() {
  test('ISO week starts on Monday and crosses calendar years without leaking other dates', () {
    final snapshot = PeriodCalendarService.build(
      granularity: Granularity.week,
      date: DateTime(2027, 1, 1),
      today: DateTime(2027, 1, 1, 22),
      tasks: [
        _task('goal', '2026-W53', scale: Granularity.week),
        _task('other', '2027-W01', scale: Granularity.week),
        _task('monday', '2026-12-28'),
        _task('outside', '2026-12-27'),
        _task('today', '2027-01-01'),
        _task('sunday', '2027-01-03'),
        _task('next', '2027-01-04'),
      ],
    );
    expect(snapshot.goals.single.id, 'goal');
    expect(snapshot.days.length, 7);
    expect(snapshot.days.first.date, DateTime(2026, 12, 28));
    expect(snapshot.days.first.hasOverdue, isTrue);
    expect(snapshot.days[4].hasOverdue, isFalse);
    expect(snapshot.days.last.date, DateTime(2027, 1, 3));
    expect(snapshot.days.expand((day) => day.tasks).map((t) => t.id), [
      'monday',
      'today',
      'sunday',
    ]);
    expect(snapshot.months, isEmpty);
  });

  test('leap, non-leap and six-row months include the right local days', () {
    for (final (year, month, count) in [
      (2024, 2, 29),
      (2026, 2, 28),
      (2026, 8, 31),
      (2026, 11, 30),
    ]) {
      final date = DateTime(year, month, 5);
      final snapshot = PeriodCalendarService.build(
        granularity: Granularity.month,
        date: date,
        today: date,
        tasks: [],
      );
      expect(snapshot.days.length, count);
      expect(snapshot.days.first.date, DateTime(year, month));
      expect(snapshot.days.last.date, DateTime(year, month, count));
    }
  });

  test(
    'year separates monthly goals from day marks and ignores deleted tasks',
    () {
      final snapshot = PeriodCalendarService.build(
        granularity: Granularity.year,
        date: DateTime(2024, 2, 29),
        today: DateTime(2024, 3, 1),
        tasks: [
          _task('annual', '2024', scale: Granularity.year),
          _task('monthly', '2024-02', scale: Granularity.month),
          _task('previous', '2023-02', scale: Granularity.month),
          _task('leap', '2024-02-29'),
          _task('cancelled', '2024-02-28', status: TaskStatus.cancelled),
          _task('complete', '2024-02-27', status: TaskStatus.done),
          _task('deleted', '2024-02-26').copyWith(deletedAtUtcMs: 100),
        ],
      );
      expect(snapshot.goals.single.id, 'annual');
      expect(snapshot.months.length, 12);
      expect(snapshot.months.expand((month) => month.days).length, 366);
      final feb = snapshot.months[1];
      expect(feb.tasks.single.id, 'monthly');
      expect(feb.days[25].tasks, isEmpty);
      expect(
        feb.days.where((d) => d.hasOverdue).single.date,
        DateTime(2024, 2, 29),
      );
      expect(snapshot.months.last.days.last.date, DateTime(2024, 12, 31));
    },
  );

  test('agenda and detail sort by state, schedule, manual order, creation and stable id', () {
    const day = '2026-12-13';
    final tasks = [
      _task('cancel', day, status: TaskStatus.cancelled),
      _task('done', day, status: TaskStatus.done, start: 240),
      _task('unscheduled', day),
      _task('late', day, start: 600),
      _task('b', day, start: 540),
      _task('a', day, start: 540),
      _task('earlier', day, start: 540, created: 0),
      _task('first', day, start: 540, order: -1),
      _task('deleted', day).copyWith(deletedAtUtcMs: 10),
    ];
    final weekly = PeriodCalendarService.build(
      granularity: Granularity.week,
      date: DateTime(2026, 12, 13),
      today: DateTime(2026, 12, 13),
      tasks: tasks,
    );
    final detail = PeriodCalendarService.tasksFor(
      tasks.reversed,
      Granularity.day,
      day,
    );
    expect(weekly.days.last.tasks, detail);
    expect(detail.map((t) => t.id), [
      'first',
      'earlier',
      'a',
      'b',
      'late',
      'unscheduled',
      'done',
      'cancel',
    ]);
    expect(tasks.first.id, 'cancel');
    expect(() => detail.clear(), throwsUnsupportedError);
  });
}
