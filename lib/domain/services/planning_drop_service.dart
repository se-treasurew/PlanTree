import '../models/granularity.dart';
import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import '../models/task_parent.dart';

/// A null period opens the matching calendar picker.
typedef TimeDropShortcut = ({String label, String? period});

/// On a goal tree a drop changes attribution only. On a time tree only
/// tasks or calendar groups of the same granularity supply a new period.
class PlanningDropService {
  const PlanningDropService();

  TaskParent? parentFor(
    PlanningSnapshot data,
    TaskItem source,
    TreeDisplayNode node,
  ) => parentDrop(data, source, node).parent;

  ({TaskParent? parent, String? reason}) parentDrop(
    PlanningSnapshot data,
    TaskItem source,
    TreeDisplayNode node,
  ) {
    ({TaskParent? parent, String? reason}) reject(String message) =>
        (parent: null, reason: message);
    if (data.tasks[source.id] != source || source.isDeleted) {
      return reject('任务已变化，请重新选择。');
    }
    final TaskParent next;
    if (node.kind == DisplayKind.independent) {
      next = const TaskParent.independent();
    } else if (node.goal case final goal?) {
      if (data.goals[goal.id] != goal) return reject('长期目标已变化，请重新选择。');
      if (!goal.canAddTasks) return reject('不能挂到已归档的长期目标。');
      next = TaskParent.goal(goal.id);
    } else if (node.task case final parent?) {
      if (data.tasks[parent.id] != parent || parent.isDeleted) {
        return reject('上级任务已变化，请重新选择。');
      }
      if (parent.id == source.id) return reject('不能将任务挂到自己。');
      if (data.archiveSource(parent) != null) return reject('不能挂到已归档的分支。');
      if (!parent.granularity.canBeParentOf(source.granularity)) {
        return reject('请选择粒度更大的任务或长期目标。');
      }
      next = TaskParent.task(parent.id);
    } else {
      return reject('请选择上级任务、长期目标或独立任务分组。');
    }
    if (next == source.parent) {
      return reject(next.isIndependent ? '这已是独立任务。' : '这已是当前上级。');
    }
    return (parent: next, reason: null);
  }

  /// Labels such as "明天" refer to the local calendar, even when the task
  /// being dragged belongs to an older month.
  List<TimeDropShortcut> shortcuts(Granularity scale, DateTime today) {
    final labels = switch (scale) {
      Granularity.day => const ['昨天', '今天', '明天', '后天'],
      Granularity.week => const ['上周', '本周', '下周'],
      Granularity.month => const ['上月', '本月', '下月'],
      Granularity.year => const ['去年', '今年', '明年'],
    };
    final picker = switch (scale) {
      Granularity.day => '选择日期',
      Granularity.week => '选择周',
      Granularity.month => '选择月份',
      Granularity.year => '选择年份',
    };
    final current = scale.periodKeyForDate(today);
    final choices = <TimeDropShortcut>[];
    for (final (i, label) in labels.indexed) {
      try {
        final key = scale.shiftPeriodKey(current, i - 1);
        if (scale.isValidPeriodKey(key)) {
          choices.add((label: label, period: key));
        }
      } on RangeError {
        // No previous year for 0001, or next year for 9999.
        continue;
      }
    }
    return [...choices, (label: picker, period: null)];
  }

  String? periodFor(
    PlanningSnapshot data,
    TaskItem source,
    TreeDisplayNode node,
  ) => rejection(data, source, node.period, node: node) == null
      ? node.period
      : null;

  /// The graph, list, shortcuts and picker share the same rejection reasons.
  String? rejection(
    PlanningSnapshot data,
    TaskItem source,
    String? period, {
    TreeDisplayNode? node,
  }) {
    if (source.isDeleted || data.tasks[source.id] != source) {
      return '任务已变化，请重新选择。';
    }
    if (!source.isTodo) return '只有待办任务可以改期。';
    if (node != null) {
      if (node.kind == DisplayKind.history) return '历史安排只读，请拖到同粒度任务或顶部改期栏。';
      if (node.kind != DisplayKind.period && node.kind != DisplayKind.task) {
        return '请拖到新的时间周期。';
      }
      if (node.scale != source.granularity) {
        return switch (source.granularity) {
          Granularity.day => '日任务请拖到另一天或顶部改期栏。',
          Granularity.week => '周任务请拖到另一周或顶部改期栏。',
          Granularity.month => '月任务请拖到另一个月或顶部改期栏。',
          Granularity.year => '年任务请拖到另一年或顶部改期栏。',
        };
      }
      if (node.period != period ||
          (node.task != null && data.tasks[node.task!.id] != node.task)) {
        return '目标已变化，请重新选择。';
      }
    }
    if (period == null || !source.granularity.isValidPeriodKey(period)) {
      return '请选择有效的目标周期。';
    }
    if (period == source.periodKey) return '已安排在 $period，请选择其他时间。';
    return null;
  }
}
