import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/granularity.dart';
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
    'a connection distinguishes invalid targets from an existing parent',
    () {
      String? reason(String id) =>
          drop.parentDrop(data, day, goals[id]!).reason;
      expect(reason('task:${day.id}'), contains('自己'));
      expect(reason('task:${week.id}'), contains('当前上级'));
      expect(reason('goal:${goal.id}'), isNull);
      expect(
        drop.parentDrop(data, week, goals['task:${day.id}']!).reason,
        contains('粒度'),
      );
      expect(
        drop
            .parentDrop(data, day.copyWith(title: '旧卡片'), goals['independent']!)
            .reason,
        contains('变化'),
      );
      expect(
        drop
            .parentDrop(data, day, time['record:${data.history.first.id}']!)
            .parent,
        isNull,
      );
    },
  );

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

  test('quick dates use today, leap days and real ISO calendar boundaries', () {
    Map<String, String?> dates(Granularity scale, DateTime today) => {
      for (final item in drop.shortcuts(scale, today)) item.label: item.period,
    };
    expect(dates(Granularity.day, DateTime(2024, 2, 28)), {
      '昨天': '2024-02-27',
      '今天': '2024-02-28',
      '明天': '2024-02-29',
      '后天': '2024-03-01',
      '选择日期': null,
    });
    final jan = DateTime(2027, 1, 1);
    expect(dates(Granularity.week, jan), {
      '上周': '2026-W52',
      '本周': '2026-W53',
      '下周': '2027-W01',
      '选择周': null,
    });
    expect(dates(Granularity.month, jan), {
      '上月': '2026-12',
      '本月': '2027-01',
      '下月': '2027-02',
      '选择月份': null,
    });
    expect(dates(Granularity.year, jan), {
      '去年': '2026',
      '今年': '2027',
      '明年': '2028',
      '选择年份': null,
    });
    for (final scale in Granularity.values) {
      for (final year in [DateTime(1), DateTime(9999, 12, 31)]) {
        final options = dates(scale, year);
        expect(
          options.values.whereType<String>().every(scale.isValidPeriodKey),
          isTrue,
        );
        expect(options.values.where((v) => v == null), hasLength(1));
      }
    }
  });

  test(
    'shortcut drops allow an empty date and reject stale or invalid inputs',
    () {
      const empty = '2027-01-11';
      expect(drop.rejection(data, day, empty), isNull);
      expect(drop.rejection(data, day, day.periodKey), contains('已安排'));
      expect(drop.rejection(data, day, '2027-02-29'), isNotNull);
      expect(drop.rejection(data, day, '2027-W01'), isNotNull);
      expect(
        drop.rejection(data, day.copyWith(title: '陈旧'), empty),
        contains('已变化'),
      );
      final old = time['record:${data.history.first.id}']!;
      expect(drop.rejection(data, day, old.period, node: old), contains('只读'));
      expect(
        drop.rejection(data, week, day.periodKey, node: time['task:${day.id}']),
        contains('另一周'),
      );
    },
  );
}
