import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/reminder_evaluation_service.dart';

TaskItem _dayTask({
  required String id,
  String title = '测试任务',
  required String periodKey,
  int? startMinute,
  int? endMinute,
  int? remindOffsetMinutes,
  int? notifiedAtUtcMs,
  TaskStatus status = TaskStatus.todo,
  int? deletedAtUtcMs,
}) {
  return TaskItem(
    id: id,
    title: title,
    granularity: Granularity.day,
    periodKey: periodKey,
    originalPeriodKey: periodKey,
    startMinute: startMinute,
    endMinute: endMinute,
    remindOffsetMinutes: remindOffsetMinutes,
    notifiedAtUtcMs: notifiedAtUtcMs,
    status: status,
    createdAtUtcMs: 1000,
    updatedAtUtcMs: 1000,
    deletedAtUtcMs: deletedAtUtcMs,
  );
}

void main() {
  const ReminderEvaluationService service = ReminderEvaluationService();

  test('fires on-time reminder (offset=0) strictly within [start, end)', () {
    final TaskItem task = _dayTask(
      id: 't1',
      title: '每日站会',
      periodKey: '2026-11-30',
      startMinute: 9 * 60,
      endMinute: 9 * 60 + 30,
      remindOffsetMinutes: 0,
    );

    expect(
      service.evaluateDueReminders(
        candidates: <TaskItem>[task],
        localNow: DateTime(2026, 11, 30, 8, 59, 59),
      ),
      isEmpty,
    );

    final List<DueReminderItem> atStart = service.evaluateDueReminders(
      candidates: <TaskItem>[task],
      localNow: DateTime(2026, 11, 30, 9, 0),
    );
    expect(atStart.length, 1);
    expect(atStart.single.notificationTitle, '每日站会');
    expect(atStart.single.notificationBody, '2026-11-30 09:00–09:30 · 准点提醒');

    // Catch-up while slot is still running
    expect(
      service.evaluateDueReminders(
        candidates: <TaskItem>[task],
        localNow: DateTime(2026, 11, 30, 9, 29, 59),
      ),
      hasLength(1),
    );

    // Slot already ended -> do not send
    expect(
      service.evaluateDueReminders(
        candidates: <TaskItem>[task],
        localNow: DateTime(2026, 11, 30, 9, 30),
      ),
      isEmpty,
    );
  });

  test('supports cross-midnight early reminder (next day 00:10 minus 30m)', () {
    final TaskItem midnightTask = _dayTask(
      id: 'cross_midnight',
      title: '零点发布值守',
      periodKey: '2026-12-01',
      startMinute: 10,
      endMinute: 40,
      remindOffsetMinutes: 30,
    );

    final List<DueReminderItem> planned = service.planReminders(
      candidates: <TaskItem>[midnightTask],
      localNow: DateTime(2026, 11, 30, 22),
    );
    expect(planned.single.triggerLocal, DateTime(2026, 11, 30, 23, 40));
    expect(planned.single.endLocal, DateTime(2026, 12, 1, 0, 40));

    expect(
      service.evaluateDueReminders(
        candidates: <TaskItem>[midnightTask],
        localNow: DateTime(2026, 11, 30, 23, 39, 59),
      ),
      isEmpty,
    );

    final List<DueReminderItem> due = service.evaluateDueReminders(
      candidates: <TaskItem>[midnightTask],
      localNow: DateTime(2026, 11, 30, 23, 40),
    );
    expect(due, hasLength(1));
    expect(due.single.triggerLocal, DateTime(2026, 11, 30, 23, 40));
    expect(due.single.endLocal, DateTime(2026, 12, 1, 0, 40));
    expect(due.single.notificationBody, '2026-12-01 00:10–00:40 · 提前 30 分钟提醒');

    expect(
      service.evaluateDueReminders(
        candidates: <TaskItem>[midnightTask],
        localNow: DateTime(2026, 12, 1, 0, 40),
      ),
      isEmpty,
    );
  });

  test('handles 24:00 (1440) end boundary accurately', () {
    final TaskItem lateTask = _dayTask(
      id: 'late',
      title: '日终归档',
      periodKey: '2026-11-30',
      startMinute: 23 * 60 + 30,
      endMinute: 1440,
      remindOffsetMinutes: 15,
    );

    final List<DueReminderItem> beforeMidnight = service.evaluateDueReminders(
      candidates: <TaskItem>[lateTask],
      localNow: DateTime(2026, 11, 30, 23, 59, 59),
    );
    expect(beforeMidnight, hasLength(1));
    expect(
      beforeMidnight.single.notificationBody,
      '2026-11-30 23:30–24:00 · 提前 15 分钟提醒',
    );

    expect(
      service.evaluateDueReminders(
        candidates: <TaskItem>[lateTask],
        localNow: DateTime(2026, 12, 1, 0, 0),
      ),
      isEmpty,
    );
  });

  test(
    'skips DONE, CANCELLED, deleted, already-notified, and unscheduled tasks',
    () {
      final List<TaskItem> candidates = <TaskItem>[
        _dayTask(
          id: 'done',
          periodKey: '2026-11-30',
          startMinute: 600,
          endMinute: 660,
          remindOffsetMinutes: 10,
          status: TaskStatus.done,
        ),
        _dayTask(
          id: 'cancelled',
          periodKey: '2026-11-30',
          startMinute: 600,
          endMinute: 660,
          remindOffsetMinutes: 10,
          status: TaskStatus.cancelled,
        ),
        _dayTask(
          id: 'deleted',
          periodKey: '2026-11-30',
          startMinute: 600,
          endMinute: 660,
          remindOffsetMinutes: 10,
          deletedAtUtcMs: 2000,
        ),
        _dayTask(
          id: 'notified',
          periodKey: '2026-11-30',
          startMinute: 600,
          endMinute: 660,
          remindOffsetMinutes: 10,
          notifiedAtUtcMs: 3000,
        ),
        _dayTask(
          id: 'no_offset',
          periodKey: '2026-11-30',
          startMinute: 600,
          endMinute: 660,
          remindOffsetMinutes: null,
        ),
        _dayTask(id: 'unscheduled', periodKey: '2026-11-30'),
      ];

      expect(
        service.evaluateDueReminders(
          candidates: candidates,
          localNow: DateTime(2026, 11, 30, 10, 0),
        ),
        isEmpty,
      );
    },
  );
}
