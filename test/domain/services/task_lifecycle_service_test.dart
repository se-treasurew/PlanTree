import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/overdue_day_page.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/task_lifecycle_service.dart';

TaskItem _dayTask({
  required String id,
  required String dayKey,
  String? originalPeriodKey,
  TaskStatus status = TaskStatus.todo,
  int deferCount = 0,
  String? parentId,
  int? startMinute,
  int? endMinute,
  int? remindOffsetMinutes,
  int? notifiedAtUtcMs,
  double sortOrder = 0.0,
}) {
  return TaskItem(
    id: id,
    title: 'Task $id',
    note: 'Note $id',
    parentId: parentId,
    granularity: Granularity.day,
    periodKey: dayKey,
    originalPeriodKey: originalPeriodKey ?? dayKey,
    deferCount: deferCount,
    startMinute: startMinute,
    endMinute: endMinute,
    remindOffsetMinutes: remindOffsetMinutes,
    notifiedAtUtcMs: notifiedAtUtcMs,
    status: status,
    sortOrder: sortOrder,
    createdAtUtcMs: 1000,
    updatedAtUtcMs: 1000,
    completedAtUtcMs: status == TaskStatus.done ? 2000 : null,
  );
}

void main() {
  const TaskLifecycleService service = TaskLifecycleService();

  group('TaskLifecycleService', () {
    for (final (scale, previous, current, end) in [
      (Granularity.day, '2024-02-29', '2024-03-01', DateTime(2024, 2, 29)),
      (Granularity.week, '2026-W53', '2027-W01', DateTime(2027, 1, 3)),
      (Granularity.month, '2026-12', '2027-01', DateTime(2026, 12, 31)),
      (Granularity.year, '2026', '2027', DateTime(2026, 12, 31)),
    ]) {
      test('${scale.name} overdue, catch-up, history and next boundary', () {
        final task = _dayTask(id: 'pending', dayKey: previous)
            .copyWith(granularity: scale);
        final today = DateTime(end.year, end.month, end.day + 1);
        final lastMinute = today.subtract(const Duration(minutes: 1));
        expect(service.isOverdue(task, lastMinute), isFalse);
        expect(service.isOverdue(task, today), isTrue);
        expect(service.suggestedDeferTarget(task, lastMinute), current);
        final older = task.copyWith(
          id: 'older', periodKey: scale.shiftPeriodKey(previous, -5),
        );
        expect(service.suggestedDeferTarget(older, today), current);
        final items = service.overdueForPeriod([
          older,
          task.copyWith(id: 'done', status: TaskStatus.done),
          task.copyWith(id: 'cancelled', status: TaskStatus.cancelled),
          task.copyWith(id: 'deleted', deletedAtUtcMs: 5000),
          task.copyWith(id: 'current', periodKey: current),
          task.copyWith(id: 'invalid', periodKey: 'invalid'),
          task,
        ], granularity: scale, localToday: today);
        expect(items.map((task) => task.id), ['pending', 'older']);
        final moved = service.prepareDefer(
          task, targetPeriodKey: current, targetSortOrder: 1, nowUtc: today.toUtc(),
        );
        expect(service.isOverdue(moved, today), isFalse);
        expect(service.isDeferredInto(moved, today), isTrue);
        expect(service.isDeferredInto(moved, end), isFalse);
        expect(service.isDeferredInto(moved.copyWith(deferCount: 0), today), isFalse);
        expect(service.isDeferredInto(moved.copyWith(deletedAtUtcMs: 6000), today), isFalse);
        final following = scale.shiftPeriodKey(current, 1);
        final later = scale.tryParsePeriodRange(following)!.start;
        expect(service.isOverdue(moved, later), isTrue);
        final twice = service.prepareDefer(
          moved, targetPeriodKey: following, targetSortOrder: 1, nowUtc: later.toUtc(),
        );
        expect(twice.originalPeriodKey, previous);
        expect(twice.deferCount, 2);
        expect(service.isDeferredInto(twice, later), isTrue);
        expect(service.isDeferredInto(twice, today), isFalse);
      });
    }

    test('evaluates overdue strictly after period end without mutating periodKey', () {
      final DateTime today = DateTime(2026, 11, 30, 9, 0);
      final TaskItem yesterdayTodo = _dayTask(id: 'd1', dayKey: '2026-11-29');
      final TaskItem todayTodo = _dayTask(id: 'd2', dayKey: '2026-11-30');
      final TaskItem yesterdayDone = _dayTask(
        id: 'd3',
        dayKey: '2026-11-29',
        status: TaskStatus.done,
      );
      final TaskItem yesterdayCancelled = _dayTask(
        id: 'd4',
        dayKey: '2026-11-29',
        status: TaskStatus.cancelled,
      );

      expect(service.isOverdue(yesterdayTodo, today), isTrue);
      expect(service.isOverdue(todayTodo, today), isFalse);
      expect(service.isOverdue(yesterdayDone, today), isFalse);
      expect(service.isOverdue(yesterdayCancelled, today), isFalse);
    });

    test('paginates overdue day tasks: recent 3 days default + effective 7-day steps', () {
      final DateTime today = DateTime(2026, 11, 30);
      final List<TaskItem> tasks = <TaskItem>[
        // Today (not overdue)
        _dayTask(id: 'today', dayKey: '2026-11-30'),
        // Within recent 3 days: Nov 29, Nov 27
        _dayTask(id: 'd_1', dayKey: '2026-11-29'),
        _dayTask(id: 'd_3', dayKey: '2026-11-27'),
        // Done task in recent 3 days (ignored)
        _dayTask(id: 'd_done', dayKey: '2026-11-28', status: TaskStatus.done),
        // Older gap -> Nov 15 & Nov 10 (within 7d of Nov 15: [Nov 9..Nov 15])
        _dayTask(id: 'd_15', dayKey: '2026-11-15'),
        _dayTask(id: 'd_10', dayKey: '2026-11-10'),
        // Even older -> Nov 01
        _dayTask(id: 'd_01', dayKey: '2026-11-01'),
      ];

      final OverdueDayPage step0 = service.buildOverdueDayPage(
        tasks,
        localToday: today,
        expansionSteps: 0,
      );
      expect(step0.recentThreeDayCount, 2);
      expect(step0.totalOverdueCount, 5);
      expect(step0.visibleTaskCount, 2);
      expect(step0.hasOlderThanThreeDays, isTrue);
      expect(step0.hasMoreEarlier, isTrue);
      expect(step0.earlierRemainingCount, 3);
      expect(
        step0.groups.map((OverdueDayGroup g) => g.periodKey).toList(),
        <String>['2026-11-29', '2026-11-27'],
      );
      expect(step0.groups.first.daysOverdue, 1);
      expect(step0.groups.last.daysOverdue, 3);

      // Step 1 jumps over empty days to anchor Nov 15 -> includes [Nov 9..Nov 15]
      final OverdueDayPage step1 = service.buildOverdueDayPage(
        tasks,
        localToday: today,
        expansionSteps: 1,
      );
      expect(step1.visibleTaskCount, 4);
      expect(step1.hasMoreEarlier, isTrue);
      expect(step1.earlierRemainingCount, 1);
      expect(
        step1.groups.map((OverdueDayGroup g) => g.periodKey).toList(),
        <String>['2026-11-29', '2026-11-27', '2026-11-15', '2026-11-10'],
      );

      // Step 2 includes Nov 01 -> all loaded
      final OverdueDayPage step2 = service.buildOverdueDayPage(
        tasks,
        localToday: today,
        expansionSteps: 2,
      );
      expect(step2.visibleTaskCount, 5);
      expect(step2.hasMoreEarlier, isFalse);
      expect(step2.earlierRemainingCount, 0);
      expect(step2.groups.last.periodKey, '2026-11-01');
    });

    test('defers forward only, preserves originalPeriodKey and resets notifiedAt', () {
      final TaskItem original = _dayTask(
        id: 'd1',
        dayKey: '2026-11-29',
        originalPeriodKey: '2026-11-28',
        deferCount: 1,
        parentId: 'w1',
        notifiedAtUtcMs: 999999,
      );

      expect(
        () => service.prepareDefer(
          original,
          targetPeriodKey: '2026-11-29',
          targetSortOrder: 1024.0,
          nowUtc: DateTime.utc(2026, 11, 30),
        ),
        throwsA(isA<InvalidPeriodTransitionException>()),
      );
      expect(
        () => service.prepareDefer(
          original,
          targetPeriodKey: '2026-11-28',
          targetSortOrder: 1024.0,
          nowUtc: DateTime.utc(2026, 11, 30),
        ),
        throwsA(isA<InvalidPeriodTransitionException>()),
      );

      final TaskItem deferred = service.prepareDefer(
        original,
        targetPeriodKey: '2026-12-01',
        targetSortOrder: 2048.0,
        nowUtc: DateTime.utc(2026, 11, 30, 8),
      );
      expect(deferred.periodKey, '2026-12-01');
      expect(deferred.originalPeriodKey, '2026-11-28');
      expect(deferred.deferCount, 2);
      expect(deferred.parentId, 'w1');
      expect(deferred.notifiedAtUtcMs, isNull);
    });

    test('handles catch-up completion, reopen, cancellation, and copy resets', () {
      final TaskItem overdue = _dayTask(
        id: 'd1',
        dayKey: '2026-11-28',
        deferCount: 2,
        parentId: 'y1',
        startMinute: 540,
        endMinute: 570,
        remindOffsetMinutes: 15,
        notifiedAtUtcMs: 777777,
      );

      final DateTime now = DateTime.utc(2026, 11, 30, 10);
      final TaskItem done = service.prepareStatusChange(
        overdue,
        newStatus: TaskStatus.done,
        nowUtc: now,
      );
      expect(done.status, TaskStatus.done);
      expect(done.periodKey, '2026-11-28');
      expect(done.deferCount, 2);
      expect(done.completedAtUtcMs, now.millisecondsSinceEpoch);

      final TaskItem reopened = service.prepareStatusChange(
        done,
        newStatus: TaskStatus.todo,
        nowUtc: now.add(const Duration(minutes: 5)),
      );
      expect(reopened.status, TaskStatus.todo);
      expect(reopened.completedAtUtcMs, isNull);

      final TaskItem copy = service.prepareCopy(
        done,
        newId: 'new-uuid-v7',
        targetPeriodKey: '2026-12-01',
        targetSortOrder: 1024.0,
        keepParentId: true,
        nowUtc: now,
      );
      expect(copy.id, 'new-uuid-v7');
      expect(copy.title, done.title);
      expect(copy.note, done.note);
      expect(copy.parentId, 'y1');
      expect(copy.periodKey, '2026-12-01');
      expect(copy.originalPeriodKey, '2026-12-01');
      expect(copy.status, TaskStatus.todo);
      expect(copy.deferCount, 0);
      expect(copy.startMinute, 540);
      expect(copy.endMinute, 570);
      expect(copy.remindOffsetMinutes, 15);
      expect(copy.notifiedAtUtcMs, isNull);
      expect(copy.completedAtUtcMs, isNull);
      expect(copy.deletedAtUtcMs, isNull);
    });

    test('computes midpoint sort orders and flags rebalance on tiny gaps', () {
      final SortOrderCalculation mid = service.computeSortOrder(
        before: 1000.0,
        after: 2000.0,
      );
      expect(mid.sortOrder, 1500.0);
      expect(mid.needsRebalance, isFalse);

      final SortOrderCalculation tight = service.computeSortOrder(
        before: 1000.0,
        after: 1000.000001,
      );
      expect(tight.needsRebalance, isTrue);
    });
  });
}
