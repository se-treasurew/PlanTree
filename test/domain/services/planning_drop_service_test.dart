import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/services/planning_drop_service.dart';
import 'package:plantree/domain/services/planning_projection_service.dart';
import 'package:plantree/domain/services/planning_trial.dart';

void main() {
  const project = PlanningProjectionService();
  const drop = PlanningDropService();
  final data = PlanningTrial.example();
  final goals = project.goals(data);
  final time = project.time(data, data.today);
  final day = data.tasks[data.history.first.taskId]!;
  final week = data.tasks[day.parentId]!;
  final goal = data.goals.values.single;

  test(
    'goal drops preserve scale order, ignore stale cards and archived parents',
    () {
      expect(
        drop.parentFor(data, day, goals['goal:${goal.id}']!),
        TaskParent.goal(goal.id),
      );
      expect(
        drop.parentFor(data, day, goals['independent']!),
        const TaskParent.independent(),
      );
      expect(drop.parentFor(data, week, goals['task:${day.id}']!), isNull);
      expect(drop.parentFor(data, day, goals['task:${week.id}']!), isNull);
      expect(
        drop.parentFor(data, day.copyWith(title: '旧数据'), goals['independent']!),
        isNull,
      );
      final closed = PlanningSnapshot(
        tasks: data.tasks.values.map(
          (t) => t.id == week.id ? t.copyWith(archivedAtUtcMs: 1) : t,
        ),
        today: data.today,
      );
      final completed = data.tasks.values.firstWhere((t) => t.isDone);
      expect(
        drop.parentFor(
          closed,
          completed,
          project.goals(closed)['task:${week.id}']!,
        ),
        isNull,
      );
    },
  );

  test('time drops never accept records, other scales or completed tasks', () {
    final old = time['record:${data.history.first.id}']!;
    final completed = data.tasks.values.firstWhere((t) => t.isDone);
    final target = time['period:${completed.periodKey}']!;
    expect(drop.periodFor(data, day, target), completed.periodKey);
    expect(
      drop.periodFor(data, day, time['task:${completed.id}']!),
      completed.periodKey,
    );
    expect(drop.periodFor(data, day, old), isNull);
    expect(drop.periodFor(data, week, target), isNull);
    expect(
      drop.periodFor(data, completed, time['period:${day.periodKey}']!),
      isNull,
    );
    expect(drop.periodFor(data, day, time['period:${day.periodKey}']!), isNull);
    expect(drop.parentFor(data, day, old), isNull);
  });
}
