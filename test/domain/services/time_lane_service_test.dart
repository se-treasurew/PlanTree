import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/canvas_layer.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/canvas_layout_service.dart';
import 'package:plantree/domain/services/planning_filter_service.dart';
import 'package:plantree/domain/services/time_lane_service.dart';
import 'package:plantree/domain/services/tree_graph_layout_service.dart';

void main() {
  const service = TimeLaneService();
  final dec = DateTime(2026, 12, 15);
  final jan = DateTime(2027, 1, 3);
  TaskItem task(String id, Granularity unit, String key, [String? parent]) =>
      TaskItem(
        id: id,
        title: id,
        granularity: unit,
        periodKey: key,
        originalPeriodKey: key,
        parentId: parent,
        createdAtUtcMs: 1,
        updatedAtUtcMs: 1,
      );
  final year = task('y', Granularity.year, '2026');
  final month = task('m', Granularity.month, '2026-12', 'y');
  final week = task('w', Granularity.week, '2026-W53', 'm');
  final day = task('d', Granularity.day, '2027-01-02', 'w');
  final direct = task('direct', Granularity.day, '2026-12-31', 'y');
  final alone = task('alone', Granularity.day, '2026-12-15');
  final data = PlanningSnapshot(
    today: dec,
    tasks: [
      year,
      month,
      week,
      day,
      direct,
      alone,
      task('unrelated', Granularity.year, '2025'),
    ],
  );
  const old = PlanRecord(
    id: 'previous',
    taskId: 'd',
    title: '原计划',
    origin: '2026-12-31',
    destination: '2027-01-02',
    wasOverdue: true,
    path: ['y', 'm', 'w'],
  );
  TimeLanes lanes(
    DateTime selected, {
    bool scope = true,
    bool parents = true,
    PlanningSnapshot? snapshot,
    List<PlanRecord> history = const [old],
  }) => service.build(
    snapshot ?? data,
    month: selected,
    onlyMonth: scope,
    keepParents: parents,
    history: history,
  );

  test('monthly view includes siblings, skips missing scales and excludes unrelated years', () {
    final result = lanes(dec);
    expect(result.references, {'y'});
    expect(
      result.tree.nodes.map((n) => n.nodeId),
      unorderedEquals([
        'task:y',
        'task:m',
        'task:w',
        'record:previous',
        'task:direct',
        'task:alone',
      ]),
    );
    expect(result.tree.ancestors('task:direct'), ['task:y']);
    expect(result.tree.ancestors('task:alone'), isEmpty);
    expect(result.tree.ancestors('record:previous'), [
      'task:w',
      'task:m',
      'task:y',
    ]);
    expect(result.tree['record:previous']!.task, isNull);
    expect(result.tree['record:previous']!.period, old.origin);
    expect(result.tree['record:previous']!.title, old.title);
  });

  test('January shares the ISO week, includes only January days and does not inflate counts', () {
    final result = lanes(jan);
    expect(result.references, {'m', 'y'});
    expect(result.tree['task:w']!.task, same(week));
    expect(result.tree['task:d']!.task, same(day));
    expect(result.tree['task:direct'], isNull);
    expect(result.tree['record:previous'], isNull);
    for (final f in [PlanningFilter.all, PlanningFilter.todo]) {
      final visible = const PlanningFilterService().apply(
        result.tree,
        data,
        f,
        date: jan,
        references: result.references,
      );
      expect(visible.taskIds, {'w', 'd'});
      expect(visible.tree.ancestors('task:d'), ['task:w', 'task:m', 'task:y']);
    }
  });

  test(
    'turning off references prunes edges but never reassigns the real task',
    () {
      final result = lanes(jan, parents: false);
      expect(result.references, isEmpty);
      expect(result.tree.roots.single.taskId, 'w');
      expect(result.tree.ancestors('task:d'), ['task:w']);
      expect(result.tree['task:w']!.task!.parentId, 'm');
      expect(day.periodKey, '2027-01-02');
    },
  );

  test(
    'all periods shows every task exactly once and preserves distinct visits',
    () {
      const second = PlanRecord(
        id: 'other',
        taskId: 'd',
        title: '早期安排',
        origin: '2026-11-29',
        destination: '2026-12-31',
        wasOverdue: false,
        path: ['y', 'm', 'w'],
      );
      final result = lanes(jan, scope: false, history: [old, second]);
      expect(result.references, isEmpty);
      expect(
        result.tree.nodes.where((n) => n.task != null),
        hasLength(data.tasks.length),
      );
      expect(result.tree.nodes.where((n) => n.record != null), hasLength(2));
      expect(result.tree['task:d']!.task, same(day));
      expect(
        result.tree.nodes.any((n) => n.kind == DisplayKind.period),
        isFalse,
      );
      expect(lanes(dec, history: const []).tree['record:previous'], isNull);
    },
  );

  test('a moved or unavailable parent never rewrites the recorded path', () {
    final moved = PlanningSnapshot(
      today: dec,
      tasks: [
        year,
        month,
        week,
        day.copyWith(parentId: 'm'),
      ],
    );
    final result = lanes(dec, snapshot: moved);
    expect(result.tree.ancestors('record:previous'), isEmpty);
    expect(result.tree['record:previous']!.record!.path, ['y', 'm', 'w']);
    final deleted = PlanningSnapshot(today: dec, tasks: [year, month, week]);
    expect(lanes(dec, snapshot: deleted).tree['record:previous'], isNull);
  });

  test('hiding the only match removes otherwise orphaned references', () {
    final fresh = PlanningSnapshot(
      today: dec,
      tasks: [
        year,
        direct.copyWith(status: TaskStatus.done, completedAtUtcMs: 1),
      ],
    );
    final result = lanes(dec, snapshot: fresh);
    final visible = const PlanningFilterService().apply(
      result.tree,
      fresh,
      PlanningFilter.all,
      date: dec,
      references: result.references,
      hidden: {CanvasLayer.completed},
    );
    expect(visible.tree.roots, isEmpty);
    expect(visible.taskIds, isEmpty);
  });

  test('four stable columns regardless of missing levels, phone rows, fold or text size', () {
    for (final scale in [1.0, 1.7]) {
      for (final collapsed in [
        <String>{},
        {'task:m'},
      ]) {
        final layout = const CanvasLayoutService().automatic(
          lanes(dec).tree,
          collapsed,
          TreeGraphOrientation.vertical,
          timeLanes: true,
          compactWidth: 320,
          scale: scale,
        );
        expect(layout.orientation, TreeGraphOrientation.horizontal);
        final stride = layout.canvasWidth / 4;
        final prev = <int, double>{};
        for (final item in layout.nodes) {
          final level = 4 - item.node.scale!.dbValue;
          expect(
            item.x + item.width / 2,
            closeTo((level + .5) * stride, .0001),
          );
          expect(item.y, greaterThanOrEqualTo(prev[level] ?? 0));
          prev[level] = item.y + item.height;
        }
        final ids = layout.nodes.map((n) => n.node.nodeId).toSet();
        expect(ids.contains('record:previous'), collapsed.isEmpty);
        final edge = layout.edges.singleWhere(
          (e) => e.toTaskId == 'task:direct',
        );
        expect(edge.fromTaskId, 'task:y');
        expect(edge.toX - edge.fromX, greaterThan(stride * 2));
        expect(ids, contains('task:alone'));
      }
    }
  });

  test(
    '10k independent tasks stay in the day lane and the viewport stays bounded',
    () {
      final large = PlanningSnapshot(
        today: dec,
        tasks: [
          for (var i = 0; i < 10000; i++)
            task('item-$i', Granularity.day, '2026-12-31'),
        ],
      );
      final tree = lanes(dec, snapshot: large).tree;
      final layout = const CanvasLayoutService().automatic(
        tree,
        {},
        TreeGraphOrientation.horizontal,
        timeLanes: true,
      );
      final index = CanvasSceneIndex(layout);
      expect(layout.nodes, hasLength(10000));
      expect(layout.edges, isEmpty);
      expect(
        index.visible(const CanvasBounds(0, 0, 1000, 720)).nodes.length,
        inInclusiveRange(1, 12),
      );
      expect(
        index.card('task:item-9999')!.x,
        greaterThan(3 * layout.canvasWidth / 4),
      );
    },
  );
}
