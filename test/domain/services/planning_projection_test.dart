import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/services/backup_validator_service.dart';
import 'package:plantree/domain/services/compact_tree_layout.dart';
import 'package:plantree/domain/services/planning_filter_service.dart';
import 'package:plantree/domain/services/planning_projection_service.dart';
import 'package:plantree/domain/services/planning_trial.dart';
import 'package:plantree/domain/services/tree_graph_layout_service.dart';

void main() {
  const project = PlanningProjectionService();
  late PlanningSnapshot data;
  late TaskItem review;
  setUp(() {
    data = PlanningTrial.example();
    review = data.tasks[data.history.first.taskId]!;
  });

  test('paths and duplicate historical visits do not inflate task totals', () {
    const filter = PlanningFilterService();
    final goals = project.goals(data);
    final deferred = filter.apply(
      goals,
      data,
      PlanningFilter.deferred,
      date: data.today,
    );
    expect(deferred.taskIds, {review.id});
    expect(deferred.tree.ancestors('task:${review.id}'), hasLength(4));
    expect(deferred.tree.nodes, hasLength(5));
    final time = project.time(data, data.today);
    final all = filter.apply(time, data, PlanningFilter.all, date: data.today);
    expect(
      all.taskIds.length,
      time.nodes.where((node) => node.task != null).length,
    );
    final todo = filter.apply(
      time,
      data,
      PlanningFilter.todo,
      date: data.today,
    );
    expect(todo.tree.nodes.where((n) => n.taskId == review.id), hasLength(1));
    expect(todo.tree.nodes.where((n) => n.record != null), isEmpty);
    final late = filter.apply(
      goals,
      data,
      PlanningFilter.overdue,
      date: data.today,
    );
    expect(late.taskIds, {review.parentId});
    final done = filter.apply(
      goals,
      data,
      PlanningFilter.done,
      date: data.today,
    );
    expect(done.taskIds, hasLength(1));
    expect(done.tree['task:${review.id}'], isNull);
    final revealed = filter.apply(
      goals,
      data,
      PlanningFilter.done,
      date: data.today,
      revealTaskId: review.id,
    );
    expect(revealed.taskIds, done.taskIds);
    expect(revealed.tree.ancestors('task:${review.id}'), hasLength(4));
    expect(revealed.tree['independent'], isNull);
    final linked = filter.apply(
      goals,
      data,
      PlanningFilter.linked,
      date: data.today,
    );
    expect(linked.tree['independent'], isNull);
    expect(linked.taskIds, hasLength(data.tasks.length - 2));
  });

  test(
    'calendar history only includes the selected scale and displayed cells',
    () {
      final date = DateTime(2027);
      expect(project.calendarPeriods(Granularity.day, date), {'2027-01-01'});
      final week = project.calendarPeriods(Granularity.week, date);
      expect(week, hasLength(8));
      expect(week, containsAll(['2026-W53', '2026-12-28', '2027-01-03']));
      final month = project.calendarPeriods(
        Granularity.month,
        DateTime(2028, 2),
      );
      expect(month, hasLength(30));
      expect(month, contains('2028-02-29'));
      expect(project.calendarPeriods(Granularity.year, date), hasLength(13));
    },
  );

  test('visible periods use the ISO week-year at a boundary', () {
    final keys = project.periodsForMonth(DateTime(2027, 1, 17));
    expect(
      keys,
      containsAll(['2027', '2027-01', '2026-W53', '2027-01-01', '2027-01-31']),
    );
    expect(keys, isNot(contains('2026-12-31')));
    expect(keys, isNot(contains('2027-02-01')));
  });

  test('portrait connectors and card bounds survive fold, history, and text scaling', () {
    for (final tree in [project.goals(data), project.time(data, data.today)]) {
      for (final folded in [
        <String>{},
        {tree.roots.first.nodeId},
      ]) {
        final scene = layoutCompactTree(
          tree,
          folded: folded,
          availableWidth: 320,
          scale: 1.15,
        );
        final rows = tree.rows(folded);
        expect(
          scene.nodes.map((item) => item.node),
          rows.map((row) => row.node),
        );
        expect(scene.edges.length, scene.nodes.length - tree.roots.length);
        double lastEnd = 0;
        for (final item in scene.nodes) {
          expect(item.y, greaterThan(lastEnd));
          expect(item.x + item.width, lessThanOrEqualTo(scene.canvasWidth));
          lastEnd = item.y + item.height;
        }
        expect(lastEnd, lessThan(scene.canvasHeight));
      }
    }
  });

  test('one goal crosses years, unrelated errands require no goal', () {
    final forest = project.goals(data);
    final goal = forest.roots.first;
    expect(goal.kind, DisplayKind.goal);
    expect(goal.children.map((child) => child.period), ['2026', '2027']);
    expect(
      forest.nodes.where((node) => node.taskId == review.id),
      hasLength(1),
    );
    expect(forest.ancestors('task:${review.id}').last, goal.nodeId);
    final independent = forest['independent']!;
    expect(independent.taskId, isNull);
    expect(independent.children.map((n) => n.title), contains('提交报销单'));
    expect(
      forest.nodes.where((n) => n.task != null),
      hasLength(data.tasks.length),
    );
  });

  test(
    'time projection distinguishes occurrences and suppresses only history',
    () {
      final tree = project.time(data, data.today);
      expect(
        tree.nodes.where((node) => node.taskId == review.id),
        hasLength(3),
      );
      expect(
        tree.nodes.map((n) => n.nodeId).toSet(),
        hasLength(tree.nodes.length),
      );
      expect(
        tree['period:2026-12-18']!.children.single.record!.wasOverdue,
        isTrue,
      );
      expect(tree['period:2026-12-21']!.children.single.task, review);
      final filtered = project.time(data, data.today, showHistory: false);
      expect(
        filtered.nodes.where((node) => node.taskId == review.id),
        hasLength(1),
      );
      expect(filtered['period:2026-12-18'], isNull);
      expect(
        filtered.nodes.where((node) => node.task != null),
        hasLength(tree.nodes.where((node) => node.task != null).length),
      );
      expect(review.parentId, isNotNull);
    },
  );

  test(
    'cross-year ISO week belongs to both months while days remain exclusive',
    () {
      final week = data.tasks.values.singleWhere(
        (t) => t.periodKey == '2026-W53',
      );
      final withDay = PlanningTrial.addTask(
        data,
        title: '下一年',
        period: '2027-01-03',
        scale: Granularity.day,
        parentId: week.id,
      );
      final dec = project.time(withDay, data.today);
      final jan = project.time(withDay, DateTime(2027, 1));
      for (final tree in [dec, jan]) {
        expect(tree['period:2026-W53']!.children.first.task, week);
        expect(
          tree.nodes.where((node) => node.taskId == week.id),
          hasLength(1),
        );
      }
      expect(dec['period:2027-01-03'], isNull);
      expect(jan['period:2027-01-03']!.title, contains('周日'));
      expect(jan['period:2027-01-03']!.children.single.title, '下一年');
      expect(
        project.monthFor(
          week.granularity,
          week.periodKey,
          DateTime(2027, 1, 3),
        ),
        DateTime(2027, 1),
      );
    },
  );

  test('ten deferrals keep exactly one actionable occurrence and no automatic overdue', () {
    for (var i = 0; i < 8; i++) {
      data = PlanningTrial.defer(data, review.id, '2026-12-${22 + i}');
    }
    final current = data.tasks[review.id]!;
    expect(current.parentId, review.parentId);
    expect(current.originalPeriodKey, review.originalPeriodKey);
    expect(current.deferCount, 10);
    expect(current.periodKey, '2026-12-29');
    expect(data.recordsFor(current.id), hasLength(10));
    expect(data.history.where((r) => r.wasOverdue), hasLength(2));
    expect(data.history.last.path, data.pathFor(current));
    final nodes = project
        .time(data, data.today)
        .nodes
        .where((n) => n.taskId == review.id);
    expect(nodes.where((n) => n.task != null), hasLength(1));
    expect(nodes.where((n) => n.record != null), hasLength(10));
    expect(
      () => PlanningTrial.defer(data, review.id, current.periodKey),
      throwsA(isA<InvalidPeriodTransitionException>()),
    );
  });

  test('parent deferral leaves all children and their dates intact', () {
    final parent = data.tasks[review.parentId]!;
    final changed = PlanningTrial.defer(data, parent.id, '2027-W01');
    for (final task in data.tasks.values.where((t) => t.id != parent.id)) {
      expect(changed.tasks[task.id], same(task));
    }
    expect(changed.history.last.origin, parent.periodKey);
    expect(changed.tasks[parent.id]!.originalPeriodKey, parent.periodKey);
  });

  test(
    'a trial goal allows skipped levels, rejects ambiguous and illegal parents',
    () {
      final linked = PlanningTrial.addGoal(data, '独立课题');
      final goal = linked.goals.keys.last;
      final result = PlanningTrial.addTask(
        linked,
        title: '记录',
        scale: Granularity.day,
        period: '2027-01-05',
        goalId: goal,
      );
      final added = result.tasks.values.last;
      expect(result.pathFor(added), ['独立课题']);
      expect(
        () => PlanningTrial.addTask(
          linked,
          title: 'x',
          scale: Granularity.day,
          period: '2027-01-05',
          parentId: review.id,
        ),
        throwsA(isA<DomainValidationException>()),
      );
      expect(
        () => PlanningTrial.addTask(
          linked,
          title: 'x',
          scale: Granularity.day,
          period: '2027-01-05',
          parentId: review.parentId,
          goalId: goal,
        ),
        throwsA(isA<DomainValidationException>()),
      );
    },
  );

  test('read-only V2 backup retains known facts without fabricating missed periods', () {
    expect(
      () => const BackupValidatorService().serializeBackup(
        data.tasks.values.toList(),
      ),
      throwsA(isA<BackupValidationException>()),
    );
    final raw = jsonEncode(
      const BackupValidatorService().serializeBackup([
        for (final task in data.tasks.values) task.copyWith(goalId: null),
        review.copyWith(
          id: '01940328-414d-77be-8f95-a9a4db0f7701',
          deletedAtUtcMs: review.updatedAtUtcMs,
        ),
      ]),
    );
    final old = PlanningTrial.readBackup(raw, data.today);
    expect(old.tasks, hasLength(data.tasks.length));
    expect(old.tasks[review.id]!.deferCount, 2);
    expect(old.history, isEmpty);
    expect(project.time(old, data.today)['period:2026-12-18'], isNull);
    expect(
      () => PlanningTrial.defer(old, review.id, '2026-12-22'),
      throwsA(isA<DomainValidationException>()),
    );
    expect(
      () => PlanningTrial.addGoal(old, '意外写入'),
      throwsA(isA<DomainValidationException>()),
    );
    expect(
      () => PlanningTrial.addTask(
        old,
        title: 'x',
        scale: Granularity.year,
        period: '2027',
      ),
      throwsA(isA<DomainValidationException>()),
    );
    expect(
      () => PlanningTrial.readBackup(
        '{"format_version":99,"tasks":[]}',
        data.today,
      ),
      throwsA(isA<BackupValidationException>()),
    );
  });

  test(
    'both graph orientations and list folding share keys, including history',
    () {
      final timeline = project.time(data, data.today);
      const layout = ForestLayoutService<TreeDisplayNode>();
      const collapsed = {'period:2026-W51'};
      final visible = timeline
          .rows(collapsed)
          .map((row) => row.node.nodeId)
          .toSet();
      expect(visible, contains('task:${review.id}'));
      expect(visible, isNot(contains('record:${data.history.last.id}')));
      for (final orientation in TreeGraphOrientation.values) {
        final result = layout.layoutForest(
          forest: timeline.roots,
          collapsedNodeIds: collapsed,
          orientation: orientation,
        );
        expect(result.nodes.map((n) => n.node.nodeId).toSet(), visible);
        for (final edge in result.edges) {
          expect(visible, containsAll([edge.fromTaskId, edge.toTaskId]));
        }
      }
    },
  );
}
