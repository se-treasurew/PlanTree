import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_edit.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/planning_edit_service.dart';
import 'package:plantree/domain/services/planning_order_service.dart';
import 'package:plantree/domain/services/planning_projection_service.dart';

void main() {
  const service = PlanningEditService();
  final now = DateTime(2026, 12, 31);
  TaskItem task(
    String id, {
    Granularity scale = Granularity.day,
    String? parent,
    double order = 0,
  }) {
    final key = scale.periodKeyForDate(now);
    return TaskItem(
      id: id,
      title: id,
      parentId: parent,
      granularity: scale,
      periodKey: key,
      originalPeriodKey: key,
      createdAtUtcMs: 0,
      updatedAtUtcMs: 1,
      sortOrder: order,
    );
  }

  final day = task('d', parent: 'w');
  final week = task('w', scale: Granularity.week, parent: 'm');
  final month = task('m', scale: Granularity.month, parent: 'y');
  final year = task('y', scale: Granularity.year);
  final all = PlanningSnapshot(tasks: [day, week, month, year], today: now);

  test('moving multiple levels preserves skipped intermediate parents', () {
    final preview = service.preview(
      PlanningEdit.move(all, ['d', 'm', 'm'], const TaskParent.independent()),
    );
    expect(preview.changes.single.before, month);
    expect(preview.changes.single.after.parent.isIndependent, isTrue);
    expect(preview.following, 2);
    expect(service.roots(all, {'d', 'w', 'y'}), [year]);
    expect(
      () => service.preview(
        PlanningEdit.move(all, ['w', 'm'], const TaskParent.task('d')),
      ),
      throwsA(isA<InvalidParentRelationException>()),
    );
    expect(
      () => service.preview(
        PlanningEdit.move(all, ['record:d'], const TaskParent.independent()),
      ),
      throwsA(isA<DomainValidationException>()),
    );
  });

  test('four different periods shift independently across an ISO year', () {
    final targets = service.shifted(all, all.tasks.keys.toSet(), 1);
    expect(targets, {
      'd': '2027-01-01',
      'w': '2027-W01',
      'm': '2027-01',
      'y': '2027',
    });
    final preview = service.preview(
      PlanningEdit.period(all, targets, defer: true),
    );
    expect(preview.changes, hasLength(4));
    for (final c in preview.changes) {
      expect(c.after.originalPeriodKey, c.before.periodKey);
      expect(c.after.parent, c.before.parent);
      expect(c.after.deferCount, 1);
    }
    expect(
      service
          .preview(PlanningEdit.period(all, targets))
          .changes
          .every((c) => c.after.deferCount == 0),
      isTrue,
    );
    expect(
      () => service.preview(
        PlanningEdit.period(all, {'m': '2026-11'}, defer: true),
      ),
      throwsA(isA<InvalidPeriodTransitionException>()),
    );
    final invalid = PlanningSnapshot(
      tasks: [
        day,
        week.copyWith(status: TaskStatus.done),
      ],
      today: now,
    );
    expect(
      () => service.preview(
        PlanningEdit.period(invalid, {'w': '2027-W02', 'd': '2027-02-01'}),
      ),
      throwsA(isA<DomainValidationException>()),
    );
  });

  test(
    'preview guard detects a new descendant but ignores unrelated writes',
    () {
      final preview = service.preview(
        PlanningEdit.move(all, ['w'], const TaskParent.independent()),
      );
      PlanningSnapshot withTask(TaskItem t) =>
          PlanningSnapshot(tasks: [...all.tasks.values, t], today: now);
      expect(
        () => service.check(preview.scope, withTask(task('other'))),
        returnsNormally,
      );
      expect(
        () =>
            service.check(preview.scope, withTask(task('added', parent: 'w'))),
        throwsA(isA<DomainValidationException>()),
      );
      expect(
        () =>
            service.check(preview.scope, withTask(day.copyWith(title: 'new'))),
        throwsA(isA<DomainValidationException>()),
      );
    },
  );

  test(
    'stable non-contiguous selections move within their own period only',
    () {
      for (final tied in [false, true]) {
        final peers = [
          for (var i = 0; i < 6; i++)
            task('$i', order: tied ? 0 : i.toDouble()),
        ];
        final input = PlanningSnapshot(tasks: [...peers, month], today: now);
        for (final entry in {
          OrderMove.first: '124035',
          OrderMove.earlier: '120435',
          OrderMove.later: '031254',
          OrderMove.last: '035124',
        }.entries) {
          final preview = service.preview(
            PlanningEdit.sort(input, ['4', '2', '1'], entry.key),
          );
          final after = {for (final c in preview.changes) c.after.id: c.after};
          expect(after.containsKey(month.id), isFalse);
          final rows = [for (final t in peers) after[t.id] ?? t]
            ..sort(PlanningOrderService.compare);
          expect(rows.map((t) => t.id).join(), entry.value);
          expect(preview.ranks['1']?.before, 2);
          expect(preview.ranks['4']?.after, entry.value.indexOf('4') + 1);
          if (!tied) expect(after.keys, everyElement(isIn(['1', '2', '4'])));
        }
      }
    },
  );

  test('already ordered block is a no-op, including selecting every task', () {
    expect(
      service
          .preview(PlanningEdit.sort(all, all.tasks.keys, OrderMove.first))
          .changes,
      isEmpty,
    );
  });

  test(
    'tied weights keep calendar creation order in both trees and previews',
    () {
      final older = task('z').copyWith(createdAtUtcMs: 1);
      final newer = task('a').copyWith(createdAtUtcMs: 2);
      final data = PlanningSnapshot(tasks: [newer, older], today: now);
      const project = PlanningProjectionService();
      for (final tree in [project.time(data, now), project.goals(data)]) {
        final ids = tree.rows({}).map((row) => row.node.task?.id).nonNulls;
        expect(ids, [older.id, newer.id]);
      }
      final preview = service.preview(
        PlanningEdit.sort(data, [newer.id], OrderMove.earlier),
      );
      expect(preview.ranks[newer.id], (before: 2, after: 1));
      expect(preview.changes.single.after.sortOrder, lessThan(older.sortOrder));
    },
  );
}
