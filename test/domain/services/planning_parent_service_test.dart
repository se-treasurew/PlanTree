import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/services/planning_parent_service.dart';

void main() {
  const service = PlanningParentService();

  test('one direct parent, independent of the calendar container', () {
    expect(TaskParent.fromIds(), const TaskParent.independent());
    expect(TaskParent.fromIds(parentId: 'a'), const TaskParent.task('a'));
    expect(TaskParent.fromIds(goalId: 'a'), const TaskParent.goal('a'));
    expect(const TaskParent.goal('a'), isNot(const TaskParent.task('a')));
    expect(
      () => TaskParent.fromIds(goalId: 'a', parentId: 'b'),
      throwsA(isA<InvalidParentRelationException>()),
    );
  });

  test('week 53 can belong to both years, while search omits archived and deleted roots', () {
    TaskItem item(String value, Granularity scale) => TaskItem(
      id: value,
      title: value,
      granularity: scale,
      originalPeriodKey: value,
      periodKey: value,
      createdAtUtcMs: 1,
      updatedAtUtcMs: 2,
    );
    final data = PlanningSnapshot(
      today: DateTime(2026, 12, 31),
      goals: const [
        LongTermGoal(
          'a',
          'Project Alpha',
          createdAtUtcMs: 1,
          updatedAtUtcMs: 2,
        ),
        LongTermGoal(
          'b',
          'Project Beta',
          createdAtUtcMs: 1,
          updatedAtUtcMs: 2,
          archivedAtUtcMs: 2,
        ),
        LongTermGoal(
          'c',
          'Project Gamma',
          createdAtUtcMs: 1,
          updatedAtUtcMs: 2,
          deletedAtUtcMs: 2,
        ),
      ],
      tasks: [
        for (final y in ['2025', '2026', '2027']) item(y, Granularity.year),
        item('2026-W50', Granularity.week),
        item('2026-12-31', Granularity.day),
      ],
    );
    final all = service.choices(
      data,
      scale: Granularity.week,
      period: '2026-W53',
      query: '',
    );
    expect(
      all.map((v) => v.title),
      containsAll(['独立任务', 'Project Alpha', '2026', '2027', '2025']),
    );
    expect(all.length, 5);
    expect(all.where((item) => item.crossPeriod).single.title, '2025');
    expect(
      service.isCrossPeriod(
        data,
        const TaskParent.task('2027'),
        Granularity.week,
        '2026-W53',
      ),
      isFalse,
    );
    expect(
      service
          .choices(
            data,
            scale: Granularity.year,
            period: '2026',
            query: 'project',
          )
          .single
          .parent,
      const TaskParent.goal('a'),
    );
  });
}
