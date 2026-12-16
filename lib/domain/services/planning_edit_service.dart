import '../models/domain_exception.dart';
import '../models/plan_batch.dart';
import '../models/planning_edit.dart';
import '../models/planning_snapshot.dart';
import '../models/task_item.dart';
import 'plan_change_service.dart';
import 'planning_branch_service.dart';
import 'planning_order_service.dart';
import 'planning_parent_service.dart';
import 'task_lifecycle_service.dart';

/// Build the same preview for the dialog and the transaction. Never trust
/// caller-supplied replacement rows or a list of visible display nodes.
class PlanningEditService {
  const PlanningEditService();
  static const _lifecycle = TaskLifecycleService();

  List<TaskItem> _selected(PlanningSnapshot data, Set<String> ids) {
    if (ids.isEmpty || ids.any((id) => !data.tasks.containsKey(id))) {
      throw const DomainValidationException('请重新选择当前任务。');
    }
    return [for (final id in ids) data.tasks[id]!]
      ..sort(PlanningOrderService.compare);
  }

  bool _below(PlanningSnapshot data, TaskItem child, Set<String> ids) {
    var current = child;
    while (current.parentId != null) {
      if (ids.contains(current.parentId)) return true;
      final parent = data.tasks[current.parentId];
      if (parent == null ||
          !parent.granularity.canBeParentOf(current.granularity)) {
        break;
      }
      current = parent;
    }
    return false;
  }

  /// Moving a selected ancestor takes its branch with it. Never flatten a
  /// chain when a rectangle contains both parent and child.
  List<TaskItem> roots(PlanningSnapshot data, Set<String> ids) =>
      _selected(data, ids).where((t) => !_below(data, t, ids)).toList();

  Map<String, String> shifted(
    PlanningSnapshot data,
    Set<String> ids,
    int delta,
  ) {
    try {
      return {
        for (final t in _selected(data, ids))
          t.id: t.granularity.shiftPeriodKey(t.periodKey, delta),
      };
    } on ArgumentError {
      throw const DomainValidationException('所选周期超出支持的日期范围。');
    } on FormatException {
      throw const DomainValidationException('所选周期超出支持的日期范围。');
    }
  }

  EditPreview preview(PlanningEdit edit, {PlanningSnapshot? currentOrder}) {
    final data = edit.data;
    final ids = edit.taskIds;
    final tasks = _selected(data, ids);
    final changes = <TaskChange>[];
    final ranks = <String, RankChange>{};
    final watched = <String, TaskItem>{};
    final goals = <String, LongTermGoal>{};
    final branches = <String>{};
    final periods = <String>{};
    var following = 0;
    void watch(TaskItem t) {
      var current = t;
      while (!watched.containsKey(current.id)) {
        watched[current.id] = current;
        final goal = data.goals[current.goalId];
        if (goal != null) goals[goal.id] = goal;
        final parent = data.tasks[current.parentId];
        if (parent == null) break;
        current = parent;
      }
    }

    for (final t in tasks) {
      watch(t);
    }

    switch (edit.kind) {
      case EditKind.reparent:
        final target = edit.parent!;
        final parent = data.tasks[target.taskId];
        if (parent != null) watch(parent);
        final goal = data.goals[target.goalId];
        if (goal != null) goals[goal.id] = goal;
        for (final t in roots(data, ids)) {
          if (t.parent == target) continue;
          final after = const PlanChangeService().move(
            data,
            t,
            target,
            t.updatedAtUtcMs,
          );
          changes.add((before: t, after: after));
          branches.add(t.id);
        }
      case EditKind.reschedule:
      case EditKind.defer:
        // A task may have been added to the destination after preview.
        // Append after the current tail without altering that new task.
        _periods(edit, tasks, changes, currentOrder ?? data);
        branches.addAll(changes.map((c) => c.before.id));
      case EditKind.order:
        periods.addAll(tasks.map((t) => t.periodKey));
        final peers = data.tasks.values.where(
          (t) => periods.contains(t.periodKey),
        );
        for (final t in peers) {
          watched[t.id] = t;
        }
        final result = const PlanningOrderService().arrange(
          peers,
          ids,
          edit.order!,
        );
        changes.addAll(result.changes);
        ranks.addAll(result.ranks);
      case EditKind.content:
        final t = tasks.single;
        final content = edit.content!;
        final next = t.copyWith(
          title: _lifecycle.validateAndNormalizeTitle(content.title),
          note: content.note,
          color: content.color,
        );
        if (next != t) changes.add((before: t, after: next));
    }
    var cross = 0;
    if (branches.isNotEmpty) {
      final after = {for (final c in changes) c.after.id: c.after};
      final next = PlanningSnapshot(
        tasks: {...data.tasks, ...after}.values,
        goals: data.goals.values,
        today: data.today,
      );
      for (final t in data.tasks.values) {
        if (!branches.contains(t.id)) {
          if (!_below(data, t, branches)) continue;
          watch(t);
          following++;
        }
        final item = after[t.id] ?? t;
        if ((after.containsKey(t.id) || after.containsKey(t.parentId)) &&
            const PlanningParentService().isCrossPeriod(
              next,
              item.parent,
              item.granularity,
              item.periodKey,
            )) {
          cross++;
        }
      }
    }
    return EditPreview(
      edit: edit,
      changes: changes,
      following: following,
      crossPeriod: cross,
      ranks: ranks,
      scope: EditScope(
        tasks: watched,
        goals: goals,
        roots: branches,
        periods: periods,
      ),
    );
  }

  void _periods(
    PlanningEdit edit,
    List<TaskItem> tasks,
    List<TaskChange> changes,
    PlanningSnapshot currentOrder,
  ) {
    final tails = <String, double>{};
    for (final t in currentOrder.tasks.values) {
      if ((tails[t.periodKey] ?? double.negativeInfinity) < t.sortOrder) {
        tails[t.periodKey] = t.sortOrder;
      }
    }
    for (final t in tasks) {
      if (!t.isTodo) {
        throw const DomainValidationException('批量改期和顺延只适用于待办任务，请调整选择。');
      }
      final key = edit.periods[t.id]!;
      _lifecycle.validatePeriodKey(key, t.granularity);
      if (key == t.periodKey && edit.kind != EditKind.defer) continue;
      final sort = (tails[key] ?? 0) + TaskLifecycleService.sortOrderStep;
      if (!sort.isFinite || sort == tails[key]) {
        throw const DomainValidationException('目标周期排序空间不足，请先整理该周期。');
      }
      tails[key] = sort;
      final after = edit.kind == EditKind.defer
          ? _lifecycle.prepareDefer(
              t,
              targetPeriodKey: key,
              targetSortOrder: sort,
              nowUtc: DateTime.fromMillisecondsSinceEpoch(
                t.updatedAtUtcMs,
                isUtc: true,
              ),
            )
          : t.copyWith(periodKey: key, sortOrder: sort, notifiedAtUtcMs: null);
      changes.add((before: t, after: after));
    }
  }

  void check(EditScope scope, PlanningSnapshot latest) {
    const guard = PlanningBranchService();
    if (scope.tasks.values.any(
          (t) => !guard.sameVersion(latest.tasks[t.id], t),
        ) ||
        scope.goals.entries.any(
          (g) => !g.value.sameVersion(latest.goals[g.key]),
        ) ||
        latest.tasks.values.any(
          (t) =>
              !scope.tasks.containsKey(t.id) &&
              (scope.periods.contains(t.periodKey) ||
                  (scope.roots.isNotEmpty && _below(latest, t, scope.roots))),
        )) {
      throw const DomainValidationException('所选任务、上级或影响范围已变化，请重新核对。整批未修改。');
    }
  }

  List<TaskChange> prepare(
    EditPreview preview,
    PlanningSnapshot latest,
    DateTime now,
  ) {
    check(preview.scope, latest);
    if (preview.changes.isEmpty) {
      throw const DomainValidationException('当前选择无需调整。');
    }
    return [
      for (final c in preview.changes)
        (
          before: latest.tasks[c.before.id]!,
          after: c.after.copyWith(
            updatedAtUtcMs: now.millisecondsSinceEpoch > c.before.updatedAtUtcMs
                ? now.millisecondsSinceEpoch
                : c.before.updatedAtUtcMs + 1,
            notifiedAtUtcMs: c.before.periodKey == c.after.periodKey
                ? latest.tasks[c.before.id]!.notifiedAtUtcMs
                : null,
          ),
        ),
    ];
  }
}
