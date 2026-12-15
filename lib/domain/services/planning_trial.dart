import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../models/domain_exception.dart';
import '../models/granularity.dart';
import '../models/planning_snapshot.dart';
import '../models/task_color.dart';
import '../models/task_item.dart';
import '../models/task_status.dart';
import 'plan_history_service.dart';
import 'planning_backup_service.dart';
import 'task_lifecycle_service.dart';

/// Short-lived trial data only. Neither demo nor imported snapshots are saved.
class PlanningTrial {
  static const _lifecycle = TaskLifecycleService();
  static const _uuid = Uuid();

  static PlanningSnapshot readBackup(String json, DateTime today) {
    final raw = jsonDecode(json);
    if (raw is! Map<String, dynamic>) {
      throw const BackupValidationException('请选择 PlanTree 导出的 JSON 任务备份。');
    }
    final data = const PlanningBackupService().parse(raw);
    return const PlanHistoryService().snapshot(
      tasks: data.tasks,
      goals: data.goals,
      events: data.events,
      today: today,
    );
  }

  static PlanningSnapshot example() {
    final day = DateTime(2026, 12, 21);
    final project = _goal('完成博士学业', day);
    final tasks = <TaskItem>[];
    TaskItem add(
      String title,
      Granularity scale,
      String key, {
      TaskItem? parent,
      String? goalId,
      TaskColor? color,
      bool done = false,
    }) {
      final task =
          _task(
            title,
            scale,
            key,
            DateTime(2026, 12, 1),
            parent?.id,
            tasks.length,
          ).copyWith(
            goalId: goalId,
            color: color,
            status: done ? TaskStatus.done : TaskStatus.todo,
            completedAtUtcMs: done ? day.millisecondsSinceEpoch : null,
          );
      tasks.add(task);
      return task;
    }

    final year = add(
      '投稿第一篇论文',
      Granularity.year,
      '2026',
      color: TaskColor.blue,
      goalId: project.id,
    );
    final month = add('完成实验部分', Granularity.month, '2026-12', parent: year);
    final week = add('核对实验结果', Granularity.week, '2026-W51', parent: month);
    add('汇总对照组样本', Granularity.day, '2026-12-17', parent: week, done: true);
    final review = add(
      '复核实验数据',
      Granularity.day,
      '2026-12-11',
      parent: week,
      color: TaskColor.orange,
    );
    add('撰写结果摘要', Granularity.week, '2026-W52', parent: month);
    add('准备论文答辩', Granularity.year, '2027', goalId: project.id);
    add('提交报销单', Granularity.week, '2026-W52', color: TaskColor.green);
    add('确认假期安排', Granularity.week, '2026-W53');

    final sample = PlanningSnapshot(
      tasks: tasks,
      today: day,
      readOnly: false,
      goals: [project],
    );
    final first = defer(
      sample,
      review.id,
      '2026-12-18',
      asOf: DateTime(2026, 12, 14),
    );
    return defer(first, review.id, '2026-12-21');
  }

  static TaskItem _task(
    String title,
    Granularity scale,
    String key,
    DateTime today,
    String? parentId,
    int index,
  ) {
    _lifecycle.validatePeriodKey(key, scale);
    final now = today.millisecondsSinceEpoch;
    return TaskItem(
      id: _uuid.v7(),
      title: _lifecycle.validateAndNormalizeTitle(title),
      granularity: scale,
      periodKey: key,
      originalPeriodKey: key,
      status: TaskStatus.todo,
      deferCount: 0,
      sortOrder: (index + 1) * 1024.0,
      createdAtUtcMs: now,
      updatedAtUtcMs: now,
      parentId: parentId,
    );
  }

  static void _requireTrial(PlanningSnapshot source) {
    if (source.isLocal) throw const DomainValidationException('本地库不支持样例操作。');
    if (source.readOnly) throw const DomainValidationException('备份只读，不能在此修改。');
  }

  static PlanningSnapshot defer(
    PlanningSnapshot source,
    String taskId,
    String target, {
    DateTime? asOf,
  }) {
    _requireTrial(source);
    final now = asOf ?? source.today;
    final task = source.tasks[taskId];
    if (task == null || !task.isTodo) {
      throw const DomainValidationException('只能顺延待办任务。');
    }
    final changed = _lifecycle.prepareDefer(
      task,
      targetPeriodKey: target,
      targetSortOrder:
          (source.tasks.length + source.history.length + 1) * 1024.0,
      nowUtc: now.toUtc(),
    );
    final record = PlanRecord(
      id: _uuid.v7(),
      taskId: taskId,
      title: task.title,
      origin: task.periodKey,
      destination: target,
      wasOverdue: _lifecycle.isOverdue(task, now),
      path: source.pathFor(task),
    );
    return PlanningSnapshot(
      tasks: source.tasks.values.map((t) => t.id == task.id ? changed : t),
      today: source.today,
      readOnly: false,
      goals: source.goals.values,
      history: [...source.history, record],
    );
  }

  static LongTermGoal _goal(String title, DateTime day) => LongTermGoal(
    _uuid.v7(),
    _lifecycle.validateAndNormalizeTitle(title),
    createdAtUtcMs: day.millisecondsSinceEpoch,
    updatedAtUtcMs: day.millisecondsSinceEpoch,
  );

  static PlanningSnapshot addGoal(PlanningSnapshot source, String title) {
    _requireTrial(source);
    return PlanningSnapshot(
      tasks: source.tasks.values,
      today: source.today,
      readOnly: false,
      goals: [...source.goals.values, _goal(title, source.today)],
      history: source.history,
    );
  }

  static PlanningSnapshot addTask(
    PlanningSnapshot source, {
    required String title,
    required Granularity scale,
    required String period,
    String? parentId,
    String? goalId,
  }) {
    _requireTrial(source);
    if (goalId != null &&
        (!source.goals.containsKey(goalId) || parentId != null)) {
      throw const DomainValidationException('请选择一个有效的上级目标。');
    }
    if (parentId != null &&
        !(source.tasks[parentId]?.granularity.canBeParentOf(scale) ?? false)) {
      throw const DomainValidationException('子任务需要比上级的时间粒度更细。');
    }
    final added = _task(
      title,
      scale,
      period,
      source.today,
      parentId,
      source.tasks.length,
    );
    return PlanningSnapshot(
      tasks: [
        ...source.tasks.values,
        added.copyWith(goalId: goalId),
      ],
      today: source.today,
      readOnly: false,
      goals: source.goals.values,
      history: source.history,
    );
  }
}
