import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/long_term_goal.dart';
import 'package:plantree/domain/models/plan_event.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/planning_backup_service.dart';

const _backup = PlanningBackupService();
const _goal = LongTermGoal('g', '课题', createdAtUtcMs: 1, updatedAtUtcMs: 2);
const _task = TaskItem(
  id: 't',
  title: '校对',
  goalId: 'g',
  granularity: Granularity.day,
  periodKey: '2026-12-15',
  originalPeriodKey: '2026-12-10',
  deferCount: 2,
  createdAtUtcMs: 1,
  updatedAtUtcMs: 5,
  planRevisionId: 'last',
);
const PlanSchedule _schedule = (start: null, end: null, remind: null);

PlanEvent _event(String id, String from, String to, [String? previous]) =>
    PlanEvent(
      id: id,
      previousId: previous,
      taskId: 't',
      action: 'defer',
      occurredAtUtcMs: previous == null ? 3 : 4,
      localDay: from,
      title: '旧标题',
      parentPath: ['当时的课题'],
      fromPeriod: from,
      toPeriod: to,
      beforeSchedule: _schedule,
      afterSchedule: _schedule,
      beforeStatus: TaskStatus.todo,
      afterStatus: TaskStatus.todo,
    );

Map<String, dynamic> _payload() => jsonDecode(
  jsonEncode(
    _backup.serialize(
      PlanningBackup(
        tasks: [_task],
        goals: [_goal],
        events: [
          _event('last', '2026-12-11', '2026-12-15', 'first'),
          _event('first', '2026-12-10', '2026-12-11'),
        ],
      ),
    ),
  ),
) as Map<String, dynamic>;

void main() {
  test(
    'restores predecessors before children and preserves actual stored paths',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = LocalPlanningRepository(db);
      final payload = _payload();
      final parsed = _backup.parse(payload);
      expect(parsed.events.map((e) => e.id), ['first', 'last']);
      expect(parsed.events.first.parentPath, ['当时的课题']);
      expect(parsed.tasks.single, _task);
      expect(await repo.restore(payload), 1);
      expect(await repo.exportBackup(), _backup.serialize(parsed));
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
      expect((await repo.load()).pathFor(_task), ['课题']);
    },
  );

  test('a failure inserting history rolls back previously restored tasks and goals', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = LocalPlanningRepository(db);
    await db.customStatement(
      """CREATE TRIGGER fail_tail BEFORE INSERT ON plan_events
      WHEN NEW.id='last' BEGIN SELECT RAISE(ABORT, 'failure'); END""",
    );
    await expectLater(repo.restore(_payload()), throwsA(anything));
    expect((await repo.load()).canRestore, isTrue);
    expect(await db.select(db.planEvents).get(), isEmpty);
  });

  test('invalid or unsupported backup structure never turns into a partial restore', () {
    void invalid(
      void Function(
        Map<String, dynamic>,
        Map<String, dynamic>,
        Map<String, dynamic>,
        Map<String, dynamic>,
      )
      mutate,
    ) {
      final data = _payload();
      Map<String, dynamic> first(String name) =>
          (data[name] as List<Object?>).first! as Map<String, dynamic>;
      mutate(data, first('tasks'), first('goals'), first('plan_events'));
      expect(
        () => _backup.parse(data),
        throwsA(isA<BackupValidationException>()),
      );
    }

    invalid((data, _, _, _) => data['format_version'] = 1);
    invalid((data, _, _, _) => data['format_version'] = 3);
    invalid((data, _, _, _) => data.remove('plan_events'));
    invalid((data, _, goal, _) => data['goals'] = [goal, goal]);
    invalid((_, task, _, _) => task['goal_id'] = 'missing');
    invalid((_, task, _, _) => task['parent_id'] = 'also');
    invalid((_, _, goal, _) => goal['status'] = 1);
    invalid((_, _, goal, _) => goal['deleted_at'] = 2);
    invalid((_, _, goal, _) => goal['color_key'] = 'unknown');
    invalid((_, _, goal, _) => goal['title'] = ' ');
    invalid((_, _, goal, _) => goal['sort_order'] = double.nan);
    invalid((_, task, _, _) => task['plan_revision_id'] = null);
    invalid((_, task, _, _) => task['plan_revision_id'] = 'not-there');
    invalid((data, _, _, event) => data['plan_events'] = [event, event]);
    invalid((_, _, _, event) => event['previous_id'] = 'last');
    invalid((_, _, _, event) => event['previous_id'] = 'missing');
    invalid((_, _, _, event) => event['task_id'] = 'orphan');
    invalid((_, _, _, event) => event['local_day'] = '2026-02-29');
    invalid((_, _, _, event) => event['from_period'] = '2026-12-17');
    invalid((_, _, _, event) => event['from_period'] = '2026-12-12');
    invalid((_, _, _, event) => event['after_status'] = 2);
    invalid((_, _, _, event) => event['parent_path'] = [false]);
    invalid((_, _, _, event) => event['after_schedule'] = {'end_minute': 100});
  });
}
