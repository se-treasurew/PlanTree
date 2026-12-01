import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/parent_candidate.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/models/task_tree_node.dart';
import 'package:plantree/domain/services/task_relation_service.dart';

TaskItem _task({
  required String id,
  required Granularity granularity,
  required String periodKey,
  String? title,
  String? parentId,
  TaskStatus status = TaskStatus.todo,
  int? deletedAtUtcMs,
  double sortOrder = 0.0,
}) {
  return TaskItem(
    id: id,
    title: title ?? 'Task $id',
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

    test('matches parent periods via range overlap including cross-month and cross-year ISO weeks', () {
      final TaskItem nov = _task(id: 'm11', granularity: Granularity.month, periodKey: '2026-11');
      final TaskItem dec = _task(id: 'm12', granularity: Granularity.month, periodKey: '2026-12');
      final TaskItem oct = _task(id: 'm10', granularity: Granularity.month, periodKey: '2026-10');
      final TaskItem y2025 = _task(id: 'y25', granularity: Granularity.year, periodKey: '2025');
      final TaskItem y2026 = _task(id: 'y26', granularity: Granularity.year, periodKey: '2026');
      final TaskItem y2027 = _task(id: 'y27', granularity: Granularity.year, periodKey: '2027');
      final TaskItem w49 = _task(id: 'w49', granularity: Granularity.week, periodKey: '2026-W49');
      final TaskItem w50 = _task(id: 'w50', granularity: Granularity.week, periodKey: '2026-W50');

      // 2026-12-01 falls in 2026-W49, 2026-12, 2026 (not 2026-W50 or 2026-11).
      expect(service.isParentPeriodMatching(childGranularity: Granularity.day, childPeriodKey: '2026-12-01', parent: w49), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.day, childPeriodKey: '2026-12-01', parent: dec), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.day, childPeriodKey: '2026-12-01', parent: y2026), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.day, childPeriodKey: '2026-12-01', parent: w50), isFalse);
      expect(service.periodDistanceDays(childGranularity: Granularity.day, childPeriodKey: '2026-12-01', parent: w50), 6);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.day, childPeriodKey: '2026-12-01', parent: nov), isFalse);
      expect(service.periodDistanceDays(childGranularity: Granularity.day, childPeriodKey: '2026-12-01', parent: nov), 1);

      // Cross-month ISO week 2026-W49 (2026-11-30..2026-12-06) overlaps both Nov and Dec.
      expect(service.isParentPeriodMatching(childGranularity: Granularity.week, childPeriodKey: '2026-W49', parent: nov), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.week, childPeriodKey: '2026-W49', parent: dec), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.week, childPeriodKey: '2026-W49', parent: oct), isFalse);

      // Cross-year ISO week 2026-W01 (2025-12-29..2026-01-04) overlaps both 2025 and 2026.
      expect(service.isParentPeriodMatching(childGranularity: Granularity.week, childPeriodKey: '2026-W01', parent: y2025), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.week, childPeriodKey: '2026-W01', parent: y2026), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.week, childPeriodKey: '2026-W01', parent: y2027), isFalse);

      // MONTH -> YEAR matching
      expect(service.isParentPeriodMatching(childGranularity: Granularity.month, childPeriodKey: '2026-12', parent: y2026), isTrue);
      expect(service.isParentPeriodMatching(childGranularity: Granularity.month, childPeriodKey: '2026-12', parent: y2025), isFalse);
    });

    test('buildParentCandidates partitions recommended vs cross-period/finished, sorts by proximity, and searches across all', () {
      final List<TaskItem> pool = <TaskItem>[
        _task(id: 'y_cur', granularity: Granularity.year, periodKey: '2026', title: '年度产品线'),
        _task(id: 'm_cur', granularity: Granularity.month, periodKey: '2026-12', title: '十二月发布'),
        _task(id: 'w_cur', granularity: Granularity.week, periodKey: '2026-W49', title: '本周核心交付'),
        _task(id: 'w_done', granularity: Granularity.week, periodKey: '2026-W49', title: '已完成周目标', status: TaskStatus.done),
        _task(id: 'm_prev', granularity: Granularity.month, periodKey: '2026-11', title: '十一月收尾'),
        _task(id: 'w_next', granularity: Granularity.week, periodKey: '2026-W50', title: '下周预研'),
        _task(id: 'y_next', granularity: Granularity.year, periodKey: '2027', title: '明年远景'),
        _task(id: 'd_self', granularity: Granularity.day, periodKey: '2026-12-01', title: '同级日任务'),
        _task(id: 'y_del', granularity: Granularity.year, periodKey: '2026', title: '已删年目标', deletedAtUtcMs: 9999),
      ];

      final ParentCandidateCatalog catalog = service.buildParentCandidates(
        childGranularity: Granularity.day,
        childPeriodKey: '2026-12-01',
        childId: 'd_self',
        currentParentId: 'm_prev',
        liveTasks: pool,
      );

      // Recommended: overlapping + TODO ordered WEEK -> MONTH -> YEAR
      expect(
        catalog.recommended.map((ParentCandidateEntry e) => e.task.id).toList(),
        <String>['w_cur', 'm_cur', 'y_cur'],
      );
      // Other candidates: active cross-period nearest first (1d, 6d, 31d), then finished (DONE)
      expect(
        catalog.otherCandidates.map((ParentCandidateEntry e) => e.task.id).toList(),
        <String>['m_prev', 'w_next', 'y_next', 'w_done'],
      );
      // Current selection preserves cross-period metadata
      expect(catalog.currentSelection?.task.id, 'm_prev');
      expect(catalog.currentSelection?.isCrossPeriod, isTrue);
      expect(catalog.currentSelection?.isFinished, isFalse);

      // Search filters across both recommended and cross-period/finished pools
      final ParentCandidateCatalog byTitle = service.buildParentCandidates(
        childGranularity: Granularity.day,
        childPeriodKey: '2026-12-01',
        currentParentId: 'm_prev',
        liveTasks: pool,
        searchQuery: '预研',
      );
      expect(byTitle.recommended, isEmpty);
      expect(byTitle.otherCandidates.map((ParentCandidateEntry e) => e.task.id), <String>['w_next']);
      expect(byTitle.currentSelection?.task.id, 'm_prev');

      final ParentCandidateCatalog byPeriodKey = service.buildParentCandidates(
        childGranularity: Granularity.day,
        childPeriodKey: '2026-12-01',
        liveTasks: pool,
        searchQuery: '2027',
      );
      expect(byPeriodKey.otherCandidates.map((ParentCandidateEntry e) => e.task.id), <String>['y_next']);
    });

    test('canReparentByDrag enforces strict partial order and rejects self, current parent, and deleted nodes', () {
      final TaskItem year = _task(id: 'y1', granularity: Granularity.year, periodKey: '2026');
      final TaskItem year2 = _task(id: 'y2', granularity: Granularity.year, periodKey: '2026');
      final TaskItem month = _task(id: 'm1', granularity: Granularity.month, periodKey: '2026-12', parentId: 'y1');
      final TaskItem week = _task(id: 'w1', granularity: Granularity.week, periodKey: '2026-W49', parentId: 'm1');
      final TaskItem day = _task(id: 'd1', granularity: Granularity.day, periodKey: '2026-12-01', parentId: 'w1');
      final TaskItem deletedYear = _task(id: 'y_del', granularity: Granularity.year, periodKey: '2026', deletedAtUtcMs: 999);

      expect(service.canReparentByDrag(draggedTask: day, targetParent: year), isTrue);
      expect(service.canReparentByDrag(draggedTask: day, targetParent: month), isTrue);
      expect(service.canReparentByDrag(draggedTask: month, targetParent: year2), isTrue);

      // Already attached to same parent -> redundant
      expect(service.canReparentByDrag(draggedTask: day, targetParent: week), isFalse);
      expect(service.canReparentByDrag(draggedTask: month, targetParent: year), isFalse);
      // Self, equal, finer, or deleted target -> forbidden
      expect(service.canReparentByDrag(draggedTask: month, targetParent: month), isFalse);
      expect(service.canReparentByDrag(draggedTask: month, targetParent: week), isFalse);
      expect(service.canReparentByDrag(draggedTask: year, targetParent: year2), isFalse);
      expect(service.canReparentByDrag(draggedTask: day, targetParent: deletedYear), isFalse);
    });
  });
}
