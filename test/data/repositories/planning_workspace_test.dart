import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/local/planning_scope.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/planning_projection_service.dart';

void main() {
  late AppDatabase db;
  late LocalTaskRepository tasks;
  late LocalPlanningRepository planning;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    DateTime now() => DateTime(2027, 1, 4);
    tasks = LocalTaskRepository(db, clockUtc: now);
    planning = LocalPlanningRepository(db, clock: now);
    await markLocalPlanning(db);
  });

  test(
    'period and task reads isolate unrelated revisions and keep exact paths',
    () async {
      final goal = await planning.saveGoal(title: '科研');
      final a = await tasks.createTask(
        CreateTaskInput(
          title: '复核',
          granularity: Granularity.day,
          periodKey: '2026-12-31',
          goalId: goal.id,
        ),
      );
      final b = await tasks.createTask(
        const CreateTaskInput(
          title: '报销',
          granularity: Granularity.week,
          periodKey: '2026-W53',
        ),
      );
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2027-01-03');
      await tasks.deferTask(taskId: a.id, targetPeriodKey: '2027-02-03');
      await tasks.deferTask(taskId: b.id, targetPeriodKey: '2027-W01');
      final current = await planning.watchCurrent().first;
      expect(current.events, isEmpty);
      expect(current.history, isEmpty);
      expect(current.tasks[a.id]!.periodKey, '2027-02-03');
      final day = (await planning.watchPeriods({'2026-12-31'}).first).single;
      expect(day.path, ['科研']);
      expect(day.wasOverdue, isTrue);
      expect(day.destination, '2027-01-03');
      final january = const PlanningProjectionService().periodsForMonth(
        DateTime(2027),
      );
      final records = await planning.watchPeriods(january).first;
      expect(
        records.map((r) => r.origin),
        unorderedEquals(['2026-W53', '2027-01-03']),
      );
      expect(await planning.watchPeriods({}).first, isEmpty);
      final all = await planning.watchPeriods(null).first;
      expect(
        all.map((r) => r.origin),
        unorderedEquals(['2026-12-31', '2026-W53', '2027-01-03']),
      );
      final journey = await planning.loadHistory(a.id);
      expect(journey.events, hasLength(3));
      expect(journey.eventsFor(b.id), isEmpty);
      expect(journey.history.first.id, day.id);
      expect(journey.history.last.destination, '2027-02-03');
      // Poison one unrelated payload. Focused reads must not decode it.
      await db.customStatement(
        "UPDATE plan_events SET parent_path = '[1]' WHERE task_id = ?",
        [b.id],
      );
      expect((await planning.loadHistory(a.id)).history, hasLength(2));
      expect(await planning.watchPeriods({'2026-12-31'}).first, hasLength(1));
      expect((await planning.loadCurrent()).tasks, hasLength(2));
      await expectLater(
        planning.loadHistory(b.id),
        throwsA(isA<BackupValidationException>()),
      );
      await planning.deleteTask((await planning.loadCurrent()).tasks[a.id]!);
      expect(await planning.watchPeriods({'2026-12-31'}).first, isEmpty);
      expect((await planning.loadHistory(a.id)).events, isEmpty);
    },
  );

  test('live refresh follows calendar writes and goal changes', () async {
    final emissions = planning.watchCurrent().map(
      (s) => (s.tasks.length, s.goals.length),
    );
    final observed = expectLater(emissions, emitsThrough((1, 1)));
    await planning.saveGoal(title: '今年');
    await tasks.createTask(
      const CreateTaskInput(
        title: '归档整理',
        granularity: Granularity.year,
        periodKey: '2027',
      ),
    );
    await observed;
  });
}
