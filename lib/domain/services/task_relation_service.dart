import '../../core/utils/period_key_utils.dart';
import '../models/app_settings.dart';
import '../models/domain_exception.dart';
import '../models/granularity.dart';
import '../models/parent_candidate.dart';
import '../models/task_item.dart';
import '../models/task_tree_node.dart';

/// Pure-Dart strict partial-order relation validation and attribution tree
/// assembly service.
///
/// Guarantees acyclic trees via `parent.granularity > child.granularity` and
/// strictly forbids rolling up child completion progress onto parent tasks.
class TaskRelationService {
  const TaskRelationService();

  /// Validates that [parent] can legally serve as the parent of a task with
  /// [childGranularity] (and optional [childId]).
  void validateParentAttachment({
    required Granularity childGranularity,
    String? childId,
    required TaskItem? parent,
  }) {
    if (parent == null) {
      throw const InvalidParentRelationException('指定的父任务不存在。');
    }
    if (parent.isDeleted) {
      throw const InvalidParentRelationException('不能将任务挂载到已软删除的父任务。');
    }
    if (childId != null && parent.id == childId) {
      throw const InvalidParentRelationException('任务不能挂载到自身。');
    }
    if (!parent.granularity.canBeParentOf(childGranularity)) {
      throw InvalidParentRelationException(
        '父任务粒度（${parent.granularity.label}）必须严格大于子任务粒度（${childGranularity.label}）。',
      );
    }
  }

  /// Returns whether dragging [draggedTask] onto [targetParent] is a valid,
  /// non-redundant reparent operation under strict partial order.
  ///
  /// Because `targetParent.granularity > draggedTask.granularity`, cycles are
  /// mathematically impossible.
  bool canReparentByDrag({
    required TaskItem draggedTask,
    required TaskItem targetParent,
  }) {
    return !draggedTask.isDeleted &&
        !targetParent.isDeleted &&
        targetParent.id != draggedTask.id &&
        targetParent.id != draggedTask.parentId &&
        targetParent.granularity.canBeParentOf(draggedTask.granularity);
  }

  /// Returns all surviving direct children attached to [parentId], ordered
  /// deterministically.
  List<TaskItem> findDirectSurvivingChildren({
    required String parentId,
    required List<TaskItem> liveTasks,
  }) {
    final List<TaskItem> children = liveTasks
        .where((TaskItem t) => !t.isDeleted && t.parentId == parentId)
        .toList();
    children.sort(_compareSiblingTasks);
    return List<TaskItem>.unmodifiable(children);
  }

  /// Assembles the full attribution forest for all surviving tasks.
  ///
  /// Tasks belonging to currently hidden views remain in the forest with
  /// `isViewHidden == true` so cross-level lineage is never lost.
  List<TaskTreeNode> buildForest({
    required List<TaskItem> liveTasks,
    required AppSettings settings,
  }) {
    final List<TaskItem> active =
        liveTasks.where((TaskItem t) => !t.isDeleted).toList();
    final Map<String, TaskItem> byId = <String, TaskItem>{
      for (final TaskItem t in active) t.id: t,
    };

    final Map<String, List<TaskItem>> childrenByParent =
        <String, List<TaskItem>>{};
    final List<TaskItem> roots = <TaskItem>[];

    for (final TaskItem task in active) {
      final String? parentId = task.parentId;
      final TaskItem? parent = parentId == null ? null : byId[parentId];
      if (parent == null ||
          parent.id == task.id ||
          !parent.granularity.canBeParentOf(task.granularity)) {
        roots.add(task);
      } else {
        childrenByParent.putIfAbsent(parent.id, () => <TaskItem>[]).add(task);
      }
    }

    roots.sort(_compareSiblingTasks);
    for (final List<TaskItem> siblings in childrenByParent.values) {
      siblings.sort(_compareSiblingTasks);
    }

    return List<TaskTreeNode>.unmodifiable(
      roots.map(
        (TaskItem root) => _buildSubtree(
          root,
          childrenByParent,
          settings,
          <String>{},
        ),
      ),
    );
  }

  /// Extracts the full connected lineage tree containing [focusTaskId]
  /// (walking up to its top-most live root ancestor).
  TaskRelationTree buildRelationTree({
    required String focusTaskId,
    required List<TaskItem> liveTasks,
    required AppSettings settings,
  }) {
    final List<TaskItem> active =
        liveTasks.where((TaskItem t) => !t.isDeleted).toList();
    final Map<String, TaskItem> byId = <String, TaskItem>{
      for (final TaskItem t in active) t.id: t,
    };

    final TaskItem? focus = byId[focusTaskId];
    if (focus == null) {
      throw TaskNotFoundException(focusTaskId);
    }

    final List<String> reversedAncestors = <String>[];
    final Set<String> visitedUp = <String>{focus.id};
    TaskItem root = focus;

    while (root.parentId != null) {
      final TaskItem? parent = byId[root.parentId!];
      if (parent == null ||
          visitedUp.contains(parent.id) ||
          !parent.granularity.canBeParentOf(root.granularity)) {
        break;
      }
      visitedUp.add(parent.id);
      reversedAncestors.add(parent.id);
      root = parent;
    }

    final Map<String, List<TaskItem>> childrenByParent =
        <String, List<TaskItem>>{};
    for (final TaskItem task in active) {
      final String? parentId = task.parentId;
      final TaskItem? parent = parentId == null ? null : byId[parentId];
      if (parent != null &&
          parent.id != task.id &&
          parent.granularity.canBeParentOf(task.granularity)) {
        childrenByParent.putIfAbsent(parent.id, () => <TaskItem>[]).add(task);
      }
    }
    for (final List<TaskItem> siblings in childrenByParent.values) {
      siblings.sort(_compareSiblingTasks);
    }

    return TaskRelationTree(
      focusTaskId: focusTaskId,
      rootNode: _buildSubtree(root, childrenByParent, settings, <String>{}),
      ancestorIds: List<String>.unmodifiable(reversedAncestors.reversed),
    );
  }

  TaskTreeNode _buildSubtree(
    TaskItem current,
    Map<String, List<TaskItem>> childrenByParent,
    AppSettings settings,
    Set<String> path,
  ) {
    final Set<String> nextPath = <String>{...path, current.id};
    final List<TaskItem> directChildren =
        childrenByParent[current.id] ?? const <TaskItem>[];

    final List<TaskTreeNode> childNodes = <TaskTreeNode>[];
    for (final TaskItem child in directChildren) {
      if (nextPath.contains(child.id)) {
        continue;
      }
      childNodes.add(_buildSubtree(child, childrenByParent, settings, nextPath));
    }

    return TaskTreeNode(
      task: current,
      children: List<TaskTreeNode>.unmodifiable(childNodes),
      isViewHidden: !settings.isGranularityVisible(current.granularity),
    );
  }

  /// Returns whether [parent]'s calendar range overlaps the child's calendar
  /// range (`[childGranularity, childPeriodKey]`).
  ///
  /// Range overlap naturally handles cross-month and cross-year ISO-8601 weeks
  /// (e.g. `2026-W49` overlaps both `2026-11` and `2026-12`).
  bool isParentPeriodMatching({
    required Granularity childGranularity,
    required String childPeriodKey,
    required TaskItem parent,
  }) {
    final LocalDateRange? childRange =
        childGranularity.tryParsePeriodRange(childPeriodKey);
    final LocalDateRange? parentRange =
        parent.granularity.tryParsePeriodRange(parent.periodKey);
    if (childRange == null || parentRange == null) {
      return false;
    }
    return _rangesOverlap(childRange, parentRange);
  }

  /// Computes the minimum calendar day gap between a child task's period and
  /// [parent]'s period (`0` when ranges overlap).
  int periodDistanceDays({
    required Granularity childGranularity,
    required String childPeriodKey,
    required TaskItem parent,
  }) {
    final LocalDateRange? childRange =
        childGranularity.tryParsePeriodRange(childPeriodKey);
    final LocalDateRange? parentRange =
        parent.granularity.tryParsePeriodRange(parent.periodKey);
    if (childRange == null || parentRange == null) {
      return 999999;
    }
    return _rangeDistanceDays(childRange, parentRange);
  }

  /// Partitions all legal live parent candidates (`parent.granularity > child`)
  /// into focused [ParentCandidateCatalog.recommended] (overlapping period +
  /// active `TODO`) and [ParentCandidateCatalog.otherCandidates] (cross-period
  /// or finished), with optional case-insensitive [searchQuery] matching.
  ParentCandidateCatalog buildParentCandidates({
    required Granularity childGranularity,
    required String childPeriodKey,
    String? childId,
    String? currentParentId,
    required List<TaskItem> liveTasks,
    String searchQuery = '',
  }) {
    final LocalDateRange? childRange =
        childGranularity.tryParsePeriodRange(childPeriodKey);
    final String normalizedQuery = searchQuery.trim().toLowerCase();

    final List<ParentCandidateEntry> recommended = <ParentCandidateEntry>[];
    final List<ParentCandidateEntry> others = <ParentCandidateEntry>[];
    ParentCandidateEntry? currentSelection;

    for (final TaskItem candidate in liveTasks) {
      if (candidate.isDeleted ||
          candidate.id == childId ||
          !candidate.granularity.canBeParentOf(childGranularity)) {
        continue;
      }

      final LocalDateRange? parentRange =
          candidate.granularity.tryParsePeriodRange(candidate.periodKey);
      final bool matching = childRange != null &&
          parentRange != null &&
          _rangesOverlap(childRange, parentRange);
      final int distanceDays = (childRange != null && parentRange != null)
          ? _rangeDistanceDays(childRange, parentRange)
          : 999999;

      final ParentCandidateEntry entry = ParentCandidateEntry(
        task: candidate,
        isMatchingPeriod: matching,
        periodDistanceDays: distanceDays,
      );

      if (currentParentId != null && candidate.id == currentParentId) {
        currentSelection = entry;
      }

      if (normalizedQuery.isNotEmpty &&
          !_matchesSearchQuery(candidate, normalizedQuery)) {
        continue;
      }

      if (entry.isRecommended) {
        recommended.add(entry);
      } else {
        others.add(entry);
      }
    }

    recommended.sort(_compareRecommendedCandidates);
    others.sort(_compareOtherCandidates);

    return ParentCandidateCatalog(
      recommended: List<ParentCandidateEntry>.unmodifiable(recommended),
      otherCandidates: List<ParentCandidateEntry>.unmodifiable(others),
      currentSelection: currentSelection,
    );
  }

  static bool _rangesOverlap(LocalDateRange a, LocalDateRange b) {
    return !a.end.isBefore(b.start) && !b.end.isBefore(a.start);
  }

  static int _rangeDistanceDays(LocalDateRange a, LocalDateRange b) {
    if (_rangesOverlap(a, b)) {
      return 0;
    }
    if (b.end.isBefore(a.start)) {
      return PeriodKeyUtils.wholeDaysBetween(b.end, a.start);
    }
    return PeriodKeyUtils.wholeDaysBetween(a.end, b.start);
  }

  static bool _matchesSearchQuery(TaskItem task, String normalizedQuery) {
    return task.title.toLowerCase().contains(normalizedQuery) ||
        task.periodKey.toLowerCase().contains(normalizedQuery) ||
        task.granularity.label.toLowerCase().contains(normalizedQuery);
  }

  static int _compareRecommendedCandidates(
    ParentCandidateEntry a,
    ParentCandidateEntry b,
  ) {
    final int granCmp =
        a.task.granularity.dbValue.compareTo(b.task.granularity.dbValue);
    if (granCmp != 0) {
      return granCmp;
    }
    final int periodCmp = a.task.periodKey.compareTo(b.task.periodKey);
    if (periodCmp != 0) {
      return periodCmp;
    }
    final int sortCmp = a.task.sortOrder.compareTo(b.task.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    final int createdCmp =
        a.task.createdAtUtcMs.compareTo(b.task.createdAtUtcMs);
    if (createdCmp != 0) {
      return createdCmp;
    }
    return a.task.id.compareTo(b.task.id);
  }

  static int _compareOtherCandidates(
    ParentCandidateEntry a,
    ParentCandidateEntry b,
  ) {
    if (a.isFinished != b.isFinished) {
      return a.isFinished ? 1 : -1;
    }
    final int distCmp = a.periodDistanceDays.compareTo(b.periodDistanceDays);
    if (distCmp != 0) {
      return distCmp;
    }
    final int granCmp =
        a.task.granularity.dbValue.compareTo(b.task.granularity.dbValue);
    if (granCmp != 0) {
      return granCmp;
    }
    final int periodCmp = b.task.periodKey.compareTo(a.task.periodKey);
    if (periodCmp != 0) {
      return periodCmp;
    }
    final int sortCmp = a.task.sortOrder.compareTo(b.task.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    final int createdCmp =
        a.task.createdAtUtcMs.compareTo(b.task.createdAtUtcMs);
    if (createdCmp != 0) {
      return createdCmp;
    }
    return a.task.id.compareTo(b.task.id);
  }

  static int _compareSiblingTasks(TaskItem a, TaskItem b) {
    final int granCmp = b.granularity.dbValue.compareTo(a.granularity.dbValue);
    if (granCmp != 0) {
      return granCmp;
    }
    final int periodCmp = a.periodKey.compareTo(b.periodKey);
    if (periodCmp != 0) {
      return periodCmp;
    }
    final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    final int createdCmp = a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
    if (createdCmp != 0) {
      return createdCmp;
    }
    return a.id.compareTo(b.id);
  }
}
