import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_tree_node.dart';
import 'package:plantree/domain/services/tree_graph_layout_service.dart';

TaskItem _task(String id, Granularity g, String period, {String? parentId}) {
  return TaskItem(
    id: id,
    title: '任务 $id',
    parentId: parentId,
    granularity: g,
    periodKey: period,
    originalPeriodKey: period,
    createdAtUtcMs: 1000,
    updatedAtUtcMs: 1000,
  );
}

bool _overlaps(TreeGraphNodeLayout a, TreeGraphNodeLayout b) {
  final bool separateX = a.x + a.width <= b.x || b.x + b.width <= a.x;
  final bool separateY = a.y + a.height <= b.y || b.y + b.height <= a.y;
  return !separateX && !separateY;
}

void main() {
  const TreeGraphLayoutService service = TreeGraphLayoutService();

  final TaskTreeNode sampleTree1 = TaskTreeNode(
    task: _task('y1', Granularity.year, '2026'),
    isViewHidden: false,
    children: <TaskTreeNode>[
      TaskTreeNode(
        task: _task('m1', Granularity.month, '2026-11', parentId: 'y1'),
        isViewHidden: false,
        children: <TaskTreeNode>[
          TaskTreeNode(
            task: _task('d1', Granularity.day, '2026-11-30', parentId: 'm1'),
            isViewHidden: false,
            children: const <TaskTreeNode>[],
          ),
          TaskTreeNode(
            task: _task('d2', Granularity.day, '2026-12-01', parentId: 'm1'),
            isViewHidden: false,
            children: const <TaskTreeNode>[],
          ),
        ],
      ),
      TaskTreeNode(
        task: _task('m2', Granularity.month, '2026-12', parentId: 'y1'),
        isViewHidden: false,
        children: const <TaskTreeNode>[],
      ),
    ],
  );

  final TaskTreeNode sampleTree2 = TaskTreeNode(
    task: _task('w1', Granularity.week, '2026-W49'),
    isViewHidden: false,
    children: <TaskTreeNode>[
      TaskTreeNode(
        task: _task('d3', Granularity.day, '2026-12-02', parentId: 'w1'),
        isViewHidden: false,
        children: const <TaskTreeNode>[],
      ),
    ],
  );

  test('canvas encloses the deepest branch and the last isolated root', () {
    final List<TaskTreeNode> forest = <TaskTreeNode>[
      sampleTree1,
      for (int i = 0; i < 1000; i++)
        TaskTreeNode(
          task: _task('root-$i', Granularity.year, '2026'),
          isViewHidden: false,
          children: const <TaskTreeNode>[],
        ),
    ];
    for (final TreeGraphOrientation orientation
        in TreeGraphOrientation.values) {
      final TreeGraphLayoutResult result = service.layoutForest(
        forest: forest,
        collapsedNodeIds: const <String>{},
        orientation: orientation,
      );
      final TreeGraphNodeLayout isolated = result.nodes.last;
      final TreeGraphNodeLayout deepest = result.nodes.firstWhere(
        (TreeGraphNodeLayout node) => node.node.task.id == 'd1',
      );
      expect(isolated.node.task.id, 'root-999');
      expect(result.edges, hasLength(4));
      if (orientation == TreeGraphOrientation.horizontal) {
        expect(
          result.canvasWidth,
          deepest.x + deepest.width + service.canvasPadding,
        );
        expect(
          result.canvasHeight,
          isolated.y + isolated.height + service.canvasPadding,
        );
      } else {
        expect(
          result.canvasWidth,
          isolated.x + isolated.width + service.canvasPadding,
        );
        expect(
          result.canvasHeight,
          deepest.y + deepest.height + service.canvasPadding,
        );
      }
    }
  });

  test('lays out multi-root horizontal forest with zero overlaps and centered parent', () {
    final TreeGraphLayoutResult result = service.layoutForest(
      forest: <TaskTreeNode>[sampleTree1, sampleTree2],
      collapsedNodeIds: const <String>{},
      orientation: TreeGraphOrientation.horizontal,
    );

    expect(result.nodes, hasLength(7));
    expect(result.edges, hasLength(5));

    // Verify zero pairwise node overlaps
    for (int i = 0; i < result.nodes.length; i++) {
      for (int j = i + 1; j < result.nodes.length; j++) {
        expect(
          _overlaps(result.nodes[i], result.nodes[j]),
          isFalse,
          reason:
              '${result.nodes[i].node.task.id} overlaps ${result.nodes[j].node.task.id}',
        );
      }
    }

    // Children sit strictly to the right of their parents
    final Map<String, TreeGraphNodeLayout> byId = <String, TreeGraphNodeLayout>{
      for (final TreeGraphNodeLayout n in result.nodes) n.node.task.id: n,
    };
    expect(byId['m1']!.x, greaterThan(byId['y1']!.x + byId['y1']!.width));
    expect(byId['d1']!.x, greaterThan(byId['m1']!.x + byId['m1']!.width));

    // Parent m1 is vertically centered between its two children d1 and d2
    final double m1CenterY = byId['m1']!.y + (byId['m1']!.height / 2);
    final double childrenMidY =
        ((byId['d1']!.y + byId['d1']!.height / 2) +
            (byId['d2']!.y + byId['d2']!.height / 2)) /
        2;
    expect(m1CenterY, closeTo(childrenMidY, 0.001));
  });

  test(
    'lays out vertical forest cleanly with children strictly below parents',
    () {
      final TreeGraphLayoutResult result = service.layoutForest(
        forest: <TaskTreeNode>[sampleTree1, sampleTree2],
        collapsedNodeIds: const <String>{},
        orientation: TreeGraphOrientation.vertical,
      );

      expect(result.nodes, hasLength(7));
      for (int i = 0; i < result.nodes.length; i++) {
        for (int j = i + 1; j < result.nodes.length; j++) {
          expect(_overlaps(result.nodes[i], result.nodes[j]), isFalse);
        }
      }

      final Map<String, TreeGraphNodeLayout> byId =
          <String, TreeGraphNodeLayout>{
            for (final TreeGraphNodeLayout n in result.nodes) n.node.task.id: n,
          };
      expect(byId['m1']!.y, greaterThan(byId['y1']!.y + byId['y1']!.height));
      expect(byId['d1']!.y, greaterThan(byId['m1']!.y + byId['m1']!.height));
    },
  );

  test('collapsing a node hides its full descendant subtree and counts hidden nodes', () {
    final TreeGraphLayoutResult collapsedRoot = service.layoutForest(
      forest: <TaskTreeNode>[sampleTree1],
      collapsedNodeIds: const <String>{'y1'},
    );
    expect(collapsedRoot.nodes, hasLength(1));
    expect(collapsedRoot.edges, isEmpty);
    expect(collapsedRoot.nodes.single.isCollapsed, isTrue);
    expect(collapsedRoot.nodes.single.hiddenDescendantCount, 4);

    final TreeGraphLayoutResult collapsedMiddle = service.layoutForest(
      forest: <TaskTreeNode>[sampleTree1],
      collapsedNodeIds: const <String>{'m1'},
    );
    expect(collapsedMiddle.nodes, hasLength(3));
    expect(collapsedMiddle.edges, hasLength(2));
    final TreeGraphNodeLayout m1 = collapsedMiddle.nodes.firstWhere(
      (TreeGraphNodeLayout n) => n.node.task.id == 'm1',
    );
    expect(m1.isCollapsed, isTrue);
    expect(m1.hiddenDescendantCount, 2);

    expect(
      service.collectExpandableIds(<TaskTreeNode>[sampleTree1, sampleTree2]),
      <String>{'y1', 'm1', 'w1'},
    );
  });
}
