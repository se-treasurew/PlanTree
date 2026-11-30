import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/models/task_tree_node.dart';
import 'package:plantree/domain/services/task_relation_service.dart';

TaskItem _task({
  required String id,
  required Granularity granularity,
  required String periodKey,
  String? parentId,
  TaskStatus status = TaskStatus.todo,
  int? deletedAtUtcMs,
  double sortOrder = 0.0,
}) {
  return TaskItem(
    id: id,
    title: 'Task $id',
    parentId: parentId,
    granularity: granularity,
    periodKey: periodKey,
    originalPeriodKey: periodKey,
    status: status,
    sortOrder: sortOrder,
    createdAtUtcMs: 1000,
    updatedAtUtcMs: 1000,
    completedAtUtcMs: status == TaskStatus.done ? 2000 : null,
    deletedAtUtcMs: deletedAtUtcMs,
  );
}

void main() {
  const TaskRelationService service = TaskRelationService();

  group('TaskRelationService', () {
    test('allows cross-level partial order (DAY -> YEAR, DAY -> MONTH, WEEK -> YEAR)', () {
      final TaskItem year = _task(
        id: 'y1',
        granularity: Granularity.year,
        periodKey: '2026',
      );
      final TaskItem month = _task(
        id: 'm1',
        granularity: Granularity.month,
        periodKey: '2026-11',
      );

      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.day,
          childId: 'd1',
          parent: year,
        ),
        returnsNormally,
      );
      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.day,
          childId: 'd1',
          parent: month,
        ),
        returnsNormally,
      );
      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.week,
          childId: 'w1',
          parent: year,
        ),
        returnsNormally,
      );
    });

    test('rejects equal/finer parent, self-reference, missing, and deleted parent', () {
      final TaskItem day = _task(
        id: 'd1',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
      );
      final TaskItem week = _task(
        id: 'w1',
        granularity: Granularity.week,
        periodKey: '2026-W49',
      );
      final TaskItem deletedYear = _task(
        id: 'y_del',
        granularity: Granularity.year,
        periodKey: '2026',
        deletedAtUtcMs: 5000,
      );

      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.day,
          childId: 'd2',
          parent: day,
        ),
        throwsA(isA<InvalidParentRelationException>()),
      );
      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.month,
          childId: 'm1',
          parent: week,
        ),
        throwsA(isA<InvalidParentRelationException>()),
      );
      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.week,
          childId: 'w1',
          parent: week,
        ),
        throwsA(isA<InvalidParentRelationException>()),
      );
      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.day,
          childId: 'd2',
          parent: null,
        ),
        throwsA(isA<InvalidParentRelationException>()),
      );
      expect(
        () => service.validateParentAttachment(
          childGranularity: Granularity.day,
          childId: 'd2',
          parent: deletedYear,
        ),
        throwsA(isA<InvalidParentRelationException>()),
      );
    });

    test('builds forest retaining hidden-view intermediate nodes without progress rollup', () {
      final TaskItem year = _task(
        id: 'y1',
        granularity: Granularity.year,
        periodKey: '2026',
        status: TaskStatus.todo,
      );
      final TaskItem weekHidden = _task(
        id: 'w1',
        granularity: Granularity.week,
        periodKey: '2026-W49',
        parentId: 'y1',
        status: TaskStatus.todo,
      );
      final TaskItem dayDone = _task(
        id: 'd1',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        parentId: 'w1',
        status: TaskStatus.done,
      );

      const AppSettings settings = AppSettings(weekViewEnabled: false);
      final List<TaskTreeNode> forest = service.buildForest(
        liveTasks: <TaskItem>[dayDone, weekHidden, year],
        settings: settings,
      );

      expect(forest, hasLength(1));
      final TaskTreeNode rootNode = forest.first;
      expect(rootNode.task.id, 'y1');
      expect(rootNode.task.status, TaskStatus.todo);
      expect(rootNode.isViewHidden, isFalse);

      expect(rootNode.children, hasLength(1));
      final TaskTreeNode weekNode = rootNode.children.first;
      expect(weekNode.task.id, 'w1');
      expect(weekNode.isViewHidden, isTrue);
      expect(weekNode.task.status, TaskStatus.todo);

      expect(weekNode.children, hasLength(1));
      expect(weekNode.children.first.task.id, 'd1');
      expect(weekNode.children.first.isViewHidden, isFalse);

      final TaskRelationTree relation = service.buildRelationTree(
        focusTaskId: 'd1',
        liveTasks: <TaskItem>[dayDone, weekHidden, year],
        settings: settings,
      );
      expect(relation.rootNode.task.id, 'y1');
      expect(relation.ancestorIds, <String>['y1', 'w1']);
    });
  });
}
