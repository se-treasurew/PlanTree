import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/plan_batch.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/plan_change_service.dart';
import 'package:plantree/domain/services/plan_history_service.dart';
import 'package:plantree/domain/services/planning_branch_service.dart';
import 'package:plantree/domain/services/planning_parent_service.dart';

const branches = PlanningBranchService();
const changes = PlanChangeService();
const history = PlanHistoryService();
final now = DateTime(2027, 1, 4, 11);
const goal = LongTermGoal('g', '论文', createdAtUtcMs: 1, updatedAtUtcMs: 1);
const root = TaskParent.goal('g');

TaskItem item(String id, Granularity scale, String period, {String? parent}) =>
    TaskItem(
      id: id,
      title: id,
      granularity: scale,
      goalId: parent == null ? 'g' : null,
      parentId: parent,
      periodKey: period,
      originalPeriodKey: period,
      createdAtUtcMs: 1,
      updatedAtUtcMs: 2,
    );

void main() {
  final year = item('y', Granularity.year, '2026');
  final month = item('m', Granularity.month, '2026-12', parent: 'y');
  final week = item(
    'w',
    Granularity.week,
    '2026-W53',
  ).copyWith(status: TaskStatus.done, completedAtUtcMs: 10);
  final day = item(
    'd',
    Granularity.day,
    '2027-01-04',
    parent: 'w',
  ).copyWith(startMinute: 600, endMinute: 660, remindOffsetMinutes: 15);
  final data = PlanningSnapshot(
    tasks: [year, month, week, day],
    goals: [goal],
    today: now,
  );
  final impact = branches.inspect(data, root);

  test('pending descendants cross completed ancestors and can move in intact subtrees', () {
    expect(impact.pending.map((t) => t.id), ['y', 'm', 'd']);
    expect(impact.direct.map((t) => t.id), ['y']);
    expect(impact.overdue, 2);
    expect(impact.scheduled, 1);
    expect(impact.reminders, 1);
    final detach = branches.separatePending(impact);
    expect(detach.keys, ['y', 'd']);
    expect(branches.preview(impact, detach, null).followsParent, {'m'});
    expect(
      branches.preview(impact, {
        ...detach,
        'm': const ChildDecision.cancel(),
      }, null).followsParent,
      isEmpty,
    );
    expect(branches.separatePending(impact, directOnly: true).keys, ['y']);
    final result = changes.prepare(
      PlanBatch(impact: impact, action: PlanAction.archive, children: detach),
      data,
      now,
    );
    expect(result.length, 2);
    expect(result.every((c) => c.after.parent.isIndependent), isTrue);
    expect(result.last.after.hasSameSchedulingState(day), isTrue);
  });

  test('cross-period preview uses the selected dates of both ends and real ISO week ranges', () {
    final tree = PlanningSnapshot(
      tasks: [
        year,
        month,
        item('w', Granularity.week, '2026-W53', parent: 'm'),
        item('d', Granularity.day, '2027-01-01', parent: 'w'),
      ],
      goals: [goal],
      today: now,
    );
    final branch = branches.inspect(tree, const TaskParent.task('y'));
    expect(branches.preview(branch, {}, '2027').crossPeriod, {'m'});
    final choices = {'m': const ChildDecision.reschedule('2027-01')};
    expect(branches.preview(branch, choices, '2027').crossPeriod, isEmpty);
    choices['w'] = const ChildDecision.reschedule('2027-W01');
    expect(branches.preview(branch, choices, '2027').crossPeriod, {'d'});
    choices['d'] = const ChildDecision.reschedule('2027-01-04');
    expect(branches.preview(branch, choices, '2027').crossPeriod, isEmpty);
    expect(tree.tasks['d']!.periodKey, '2027-01-01');
  });

  test(
    'period lookups stay local to the read and respect scale and leap years',
    () {
      final index = PlanPeriodIndex();
      final day = index.range(Granularity.day, '2028-02-29');
      expect(day?.start, DateTime(2028, 2, 29));
      expect(index.range(Granularity.day, '2028-02-29'), same(day));
      expect(index.range(Granularity.week, '2028-02-29'), isNull);
      expect(index.range(Granularity.day, '2027-02-29'), isNull);
      expect(
        index.range(Granularity.week, '2026-W53')?.end,
        DateTime(2027, 1, 3),
      );
      expect(index.range(Granularity.week, '2027-W53'), isNull);
      expect(
        PlanPeriodIndex().range(Granularity.day, '2028-02-29'),
        isNot(same(day)),
      );
    },
  );

  test('only explicit selections change and illegal scope is rejected', () {
    final plan = PlanBatch(impact: impact, action: PlanAction.complete);
    expect(changes.prepare(plan, data, now), isEmpty);
    for (final invalid in [
      PlanBatch(
        impact: impact,
        action: PlanAction.complete,
        children: const {'w': ChildDecision.cancel()},
      ),
      PlanBatch(
        impact: impact,
        action: PlanAction.archive,
        children: const {'d': ChildDecision.complete()},
      ),
      PlanBatch(
        impact: impact,
        action: PlanAction.complete,
        children: const {'d': ChildDecision.move(TaskParent.task('y'))},
      ),
      PlanBatch(
        impact: impact,
        action: PlanAction.archive,
        children: const {'fake': ChildDecision.cancel()},
      ),
      PlanBatch(impact: impact, action: PlanAction.cancel),
    ]) {
      expect(
        () => changes.prepare(invalid, data, now),
        throwsA(isA<DomainException>()),
      );
    }
  });

  test('an inherited archive excludes all nested targets, explicit child archive survives', () {
    final archived = PlanningSnapshot(
      tasks: [year.copyWith(archivedAtUtcMs: 5), month, week, day],
      goals: [goal],
      today: now,
    );
    expect(archived.archiveSource(month), 'y');
    expect(archived.archiveSource(day), isNull);
    final options = const PlanningParentService().choices(
      archived,
      scale: Granularity.day,
      period: day.periodKey,
      query: '',
    );
    expect(options.map((o) => o.parent.taskId).whereType<String>(), ['w']);
    final explicit = month.copyWith(archivedAtUtcMs: 3);
    expect(archived.archiveSource(explicit), 'm');
    expect(data.archiveSource(explicit), 'm');
  });

  test('only period changes close an occurrence, in chain order even after a clock correction', () {
    final original = day.copyWith(
      periodKey: '2027-01-03',
      originalPeriodKey: '2027-01-03',
    );
    final moved = day.copyWith(planRevisionId: 'move');
    final edited = moved.copyWith(
      planRevisionId: 'edit',
      title: '改名',
      startMinute: 610,
    );
    final a = history.revision(
      id: 'move',
      operationId: 'a',
      before: original,
      after: moved,
      path: ['旧目标'],
      nextPath: ['旧目标'],
      now: now,
    );
    final b = history.revision(
      id: 'edit',
      operationId: 'b',
      before: moved,
      after: edited,
      path: ['新目标'],
      nextPath: ['新目标'],
      now: now.subtract(const Duration(days: 2)),
    );
    final snapshot = history.snapshot(
      tasks: [edited],
      goals: [],
      events: [b, a],
      today: now,
    );
    expect(snapshot.events.map((e) => e.action), ['reschedule', 'schedule']);
    expect(snapshot.history.single.wasOverdue, isTrue);
    expect(snapshot.history.single.title, 'd');
    expect(snapshot.history.single.path, ['旧目标']);
    expect(snapshot.history.single.schedule?.start, 600);
    expect(snapshot.events.last.afterTitle, '改名');
    expect(
      () =>
          history.snapshot(tasks: [edited], goals: [], events: [b], today: now),
      throwsA(isA<DomainException>()),
    );
  });

  test(
    'ISO week 53 is not late on Sunday, completed tasks never become overdue',
    () {
      for (final when in [DateTime(2027, 1, 3, 23, 59), now]) {
        for (final done in [false, true]) {
          final source = done
              ? week
              : week.copyWith(status: TaskStatus.todo, completedAtUtcMs: null);
          final target = source.copyWith(
            periodKey: '2027-W01',
            planRevisionId: 'r',
            deferCount: 1,
          );
          final event = history.revision(
            id: 'r',
            operationId: 'o',
            before: source,
            after: target,
            path: [],
            nextPath: [],
            now: when,
          );
          final snapshot = history.snapshot(
            tasks: [target],
            goals: [],
            events: [event],
            today: now,
          );
          expect(snapshot.history.single.wasOverdue, !done && when == now);
          expect(event.action, 'defer');
        }
      }
    },
  );
}
