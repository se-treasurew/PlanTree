import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/canvas_layer.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/planning_filter_service.dart';
import 'package:plantree/domain/services/planning_projection_service.dart';
import 'package:plantree/domain/services/planning_trial.dart';

void main() {
  const project = PlanningProjectionService();
  const service = PlanningFilterService();
  late PlanningSnapshot data;
  late TaskItem review;
  late TaskItem independent;
  late TaskItem child;

  setUp(() {
    final original = PlanningTrial.example();
    review = original.tasks[original.history.first.taskId]!;
    independent = original.tasks.values.firstWhere(
      (t) => t.parent.isIndependent,
    );
    child = review.copyWith(
      id: 'independent-day',
      title: '临时跟进',
      parentId: independent.id,
      goalId: null,
    );
    data = PlanningSnapshot(
      tasks: [
        for (final t in original.tasks.values)
          if (t.id == review.parentId)
            t.copyWith(status: TaskStatus.done, completedAtUtcMs: 1)
          else if (t.id == independent.id)
            t.copyWith(status: TaskStatus.cancelled)
          else
            t,
        child,
      ],
      goals: original.goals.values,
      history: original.history,
      today: original.today,
    );
  });

  PlanningMatches apply(
    TreeProjection source,
    Set<CanvasLayer> hidden, {
    PlanningFilter filter = PlanningFilter.all,
    String? reveal,
  }) => service.apply(
    source,
    data,
    filter,
    date: data.today,
    hidden: hidden,
    revealTaskId: reveal,
  );

  test(
    'paint-only layers preserve the projection and count only current tasks',
    () {
      final source = project.time(data, data.today);
      final result = apply(source, {
        CanvasLayer.colors,
        CanvasLayer.links,
        CanvasLayer.notes,
      });
      expect(result.tree, same(source));
      expect(
        result.taskIds,
        source.nodes.map((n) => n.task?.id).nonNulls.toSet(),
      );
    },
  );

  test('finished and cancelled ancestors keep their pending descendants, without inflating totals', () {
    final source = project.goals(data);
    final hidden = {CanvasLayer.completed, CanvasLayer.cancelled};
    final result = apply(source, hidden);
    expect(result.tree['task:${review.parentId}']!.task!.isDone, isTrue);
    expect(result.tree['task:${independent.id}']!.task!.isCancelled, isTrue);
    expect(
      result.taskIds,
      data.tasks.values.where((t) => t.isTodo).map((t) => t.id).toSet(),
    );
    expect(result.tree.ancestors('task:${review.id}'), hasLength(4));
    expect(result.tree['task:${child.id}']!.task, same(child));
    final time = apply(project.time(data, data.today), hidden);
    expect(time.tree['task:${review.parentId}'], isNull);
    expect(time.tree['task:${review.id}'], isNotNull);
    expect(source.nodes.where((n) => n.task?.isDone == true), hasLength(2));
  });

  test(
    'hiding the independent group matches actual ancestry in both perspectives',
    () {
      for (final source in [
        project.goals(data),
        project.time(data, data.today),
      ]) {
        final result = apply(source, {CanvasLayer.independent});
        expect(result.tree['independent'], isNull);
        expect(result.tree['task:${independent.id}'], isNull);
        expect(result.tree['task:${child.id}'], isNull);
        expect(result.tree['task:${review.id}'], isNotNull);
        final peek = apply(source, {CanvasLayer.independent}, reveal: child.id);
        expect(peek.tree['task:${child.id}'], isNotNull);
        expect(peek.taskIds, result.taskIds);
      }
    },
  );

  test(
    'a user filter and visibility layers intersect without counting path nodes',
    () {
      final source = project.goals(data);
      final result = apply(source, {
        CanvasLayer.completed,
      }, filter: PlanningFilter.done);
      expect(result.taskIds, isEmpty);
      expect(result.tree.nodes, isEmpty);
      final peek = apply(
        source,
        {CanvasLayer.completed},
        filter: PlanningFilter.done,
        reveal: review.parentId,
      );
      expect(peek.taskIds, isEmpty);
      expect(peek.tree['task:${review.parentId}'], isNotNull);
      expect(peek.tree['task:${review.id}'], isNull);
    },
  );

  test('pruning keeps real read-only records and their calendar buckets', () {
    final source = project.time(data, data.today);
    final result = apply(source, {
      CanvasLayer.cancelled,
      CanvasLayer.completed,
    });
    for (final event in data.history) {
      final id = 'record:${event.id}';
      expect(result.tree[id]!.record, same(event));
      expect(result.tree[id]!.task, isNull);
      expect(result.tree.ancestors(id).first, 'period:${event.origin}');
    }
    final filtered = apply(source, {
      CanvasLayer.completed,
    }, filter: PlanningFilter.todo);
    expect(filtered.tree.nodes.where((n) => n.record != null), isEmpty);
  });

  test('empty month remains available and free of stale period containers', () {
    final single = PlanningSnapshot(
      tasks: [independent, child],
      today: data.today,
    );
    final tree = service
        .apply(
          project.time(single, single.today),
          single,
          PlanningFilter.all,
          date: single.today,
          hidden: {CanvasLayer.independent},
        )
        .tree;
    expect(tree.nodes.single.scale, Granularity.month);
    expect(tree.nodes.single.children, isEmpty);
    expect(single.tasks[child.id]!.parentId, independent.id);
  });
}
