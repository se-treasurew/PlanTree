import '../models/plan_batch.dart';
import '../models/planning_edit.dart';
import '../models/task_item.dart';
import 'task_lifecycle_service.dart';

typedef PeriodOrder = ({
  List<TaskChange> changes,
  Map<String, RankChange> ranks,
});

/// Reorder within each calendar period, even when displayed under different
/// goals. Assign new weights to selected runs only, unless a gap is exhausted.
class PlanningOrderService {
  const PlanningOrderService();
  static const _step = TaskLifecycleService.sortOrderStep;

  static int compare(TaskItem a, TaskItem b) {
    final period = a.periodKey.compareTo(b.periodKey);
    return period != 0 ? period : TaskLifecycleService.comparePeriodTasks(a, b);
  }

  PeriodOrder arrange(
    Iterable<TaskItem> peers,
    Set<String> ids,
    OrderMove move,
  ) {
    final groups = <String, List<TaskItem>>{};
    for (final t in peers) {
      (groups[t.periodKey] ??= []).add(t);
    }
    final changes = <TaskChange>[];
    final ranks = <String, RankChange>{};
    for (final tasks in groups.values) {
      tasks.sort(compare);
      final result = _arrange(tasks, ids, move);
      final positions = {
        for (var i = 0; i < tasks.length; i++) tasks[i].id: i + 1,
      };
      var moved = false;
      for (var i = 0; i < result.length; i++) {
        final id = result[i].id;
        if (ids.contains(id) && positions[id] != i + 1) {
          ranks[id] = (before: positions[id]!, after: i + 1);
          moved = true;
        }
      }
      if (!moved) continue;
      final weights = _weights(result, ids);
      for (var i = 0; i < result.length; i++) {
        final t = result[i];
        final weight = weights == null ? (i + 1) * _step : weights[i];
        if (weight != t.sortOrder) {
          changes.add((before: t, after: t.copyWith(sortOrder: weight)));
        }
      }
    }
    return (changes: changes, ranks: ranks);
  }

  List<TaskItem> _arrange(
    List<TaskItem> tasks,
    Set<String> ids,
    OrderMove move,
  ) {
    bool selected(TaskItem item) => ids.contains(item.id);
    if (move == OrderMove.first || move == OrderMove.last) {
      final block = tasks.where(selected);
      final others = tasks.where((t) => !selected(t));
      return move == OrderMove.first
          ? [...block, ...others]
          : [...others, ...block];
    }
    final earlier = move == OrderMove.earlier;
    final result = (earlier ? tasks : tasks.reversed).toList();
    for (var i = 1; i < result.length; i++) {
      final task = result[i];
      if (selected(task) && !selected(result[i - 1])) {
        result[i] = result[i - 1];
        result[i - 1] = task;
      }
    }
    return earlier ? result : result.reversed.toList();
  }

  List<double>? _weights(List<TaskItem> tasks, Set<String> ids) {
    final weights = [for (final t in tasks) t.sortOrder];
    var end = 0;
    while (end < tasks.length) {
      if (!ids.contains(tasks[end].id)) {
        end++;
        continue;
      }
      final start = end;
      while (end < tasks.length && ids.contains(tasks[end].id)) {
        end++;
      }
      final left = start == 0 ? null : weights[start - 1];
      final right = end == tasks.length ? null : weights[end];
      final step = left == null || right == null
          ? _step
          : (right - left) / (end - start + 1);
      if (!step.isFinite || step <= TaskLifecycleService.minSortOrderGap) {
        return null;
      }
      for (var i = start; i < end; i++) {
        final weight = left == null
            ? right! - (end - i) * step
            : left + (i - start + 1) * step;
        if (!weight.isFinite ||
            (i > 0 && weight <= weights[i - 1]) ||
            (right != null && weight >= right)) {
          return null;
        }
        weights[i] = weight;
      }
    }
    return weights;
  }
}
