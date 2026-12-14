import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/domain_exception.dart';
import '../../domain/models/plan_event.dart';
import '../../domain/models/planning_snapshot.dart';
import '../../domain/models/task_color.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_parent.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/planning_repository.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/planning_backup_service.dart';
import '../../domain/services/task_lifecycle_service.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import 'local_task_repository.dart';

part 'planning_storage.dart';

/// All P2 mutations are scoped to the isolated offline database. A task uses the
/// same validators, notification rules and transactional deletes as the calendar.
class LocalPlanningRepository implements PlanningRepository {
  LocalPlanningRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _tasks = LocalTaskRepository(_db, clockUtc: clock);

  final AppDatabase _db;
  final LocalTaskRepository _tasks;
  final DateTime Function() _clock;
  static const _lifecycle = TaskLifecycleService();
  static const _uuid = Uuid();

  Future<T> _write<T>(Future<T> Function() action) => _db.transaction(() async {
    await requireOfflinePlanning(_db);
    await markLocalPlanning(_db);
    return action();
  });

  @override
  Future<PlanningSnapshot> load() => _db.transaction(() async {
    await requireOfflinePlanning(_db);
    final goals =
        await (_db.select(_db.longTermGoals)
              ..where((g) => g.deletedAt.isNull())
              ..orderBy([
                (g) => OrderingTerm.asc(g.archivedAt.isNotNull()),
                (g) => OrderingTerm.asc(g.sortOrder),
                (g) => OrderingTerm.asc(g.id),
              ]))
            .get();
    final tasks = await _tasks.getAllLive();
    return PlanningSnapshot(
      tasks: tasks,
      goals: goals.map(_goal),
      today: _clock().toLocal(),
      readOnly: false,
      isLocal: true,
      canRestore: tasks.isEmpty && goals.isEmpty && await _empty(_db),
    );
  });

  @override
  Future<LongTermGoal> saveGoal({
    LongTermGoal? previous,
    required String title,
    String? note,
    TaskColor? color,
  }) => _write(() async {
    final normalized = _lifecycle.validateAndNormalizeTitle(title);
    final now = _clock().millisecondsSinceEpoch;
    if (previous != null) await _checkGoal(previous);
    final order = previous?.sortOrder ?? await _nextGoalOrder();
    final goal = LongTermGoal(
      previous?.id ?? _uuid.v7(),
      normalized,
      note: note,
      color: color,
      sortOrder: order,
      createdAtUtcMs: previous?.createdAtUtcMs ?? now,
      updatedAtUtcMs: previous == null ? now : _nextTime(previous, now),
      completedAtUtcMs: previous?.completedAtUtcMs,
      archivedAtUtcMs: previous?.archivedAtUtcMs,
    );
    if (previous == null) {
      await _db.into(_db.longTermGoals).insert(_goalInsert(goal));
    } else {
      await (_db.update(
        _db.longTermGoals,
      )..where((g) => g.id.equals(goal.id))).write(
        LongTermGoalsCompanion(
          title: Value(goal.title),
          note: Value(goal.note),
          colorKey: Value(goal.color?.key),
          updatedAt: Value(goal.updatedAtUtcMs),
        ),
      );
    }
    return goal;
  });

  Future<double> _nextGoalOrder() async {
    final max = _db.longTermGoals.sortOrder.max();
    final row = await (_db.selectOnly(
      _db.longTermGoals,
    )..addColumns([max])).getSingle();
    return (row.read(max) ?? 0.0) + 1024.0;
  }

  int _nextTime(LongTermGoal goal, int now) =>
      now > goal.updatedAtUtcMs ? now : goal.updatedAtUtcMs + 1;

  Future<void> _checkGoal(LongTermGoal goal) async {
    final row = await (_db.select(
      _db.longTermGoals,
    )..where((g) => g.id.equals(goal.id))).getSingleOrNull();
    if (row == null ||
        row.deletedAt != null ||
        row.updatedAt != goal.updatedAtUtcMs) {
      throw const DomainValidationException('长期目标已变化，请重新查看。');
    }
  }

  @override
  Future<void> changeGoal(
    LongTermGoal goal,
    GoalAction action,
  ) => _write(() async {
    await _checkGoal(goal);
    final now = _nextTime(goal, _clock().millisecondsSinceEpoch);
    final update = LongTermGoalsCompanion(updatedAt: Value(now));
    final LongTermGoalsCompanion changes;
    switch (action) {
      case GoalAction.complete:
      case GoalAction.reopen:
        final done = action == GoalAction.complete;
        if (done == goal.isDone) return;
        changes = update.copyWith(
          status: Value(done ? 1 : 0),
          completedAt: Value(done ? now : null),
        );
      case GoalAction.archive:
      case GoalAction.unarchive:
        final archive = action == GoalAction.archive;
        if (archive == goal.isArchived) return;
        changes = update.copyWith(archivedAt: Value(archive ? now : null));
      case GoalAction.delete:
        await (_db.update(
          _db.tasks,
        )..where((t) => t.goalId.equals(goal.id) & t.deletedAt.isNull())).write(
          TasksCompanion(goalId: const Value(null), updatedAt: Value(now)),
        );
        changes = update.copyWith(deletedAt: Value(now));
    }
    await (_db.update(
      _db.longTermGoals,
    )..where((g) => g.id.equals(goal.id))).write(changes);
  });

  @override
  Future<TaskItem> createTask(CreateTaskInput input) =>
      _write(() => _tasks.createTask(input));

  @override
  Future<void> reparent(TaskItem task, TaskParent target) => _write(() async {
    await _tasks.updateTask(
      UpdateTaskInput(
        taskId: task.id,
        expectedParent: task.parent,
        parent: target,
      ),
    );
  });

  @override
  Future<void> editTask(
    TaskItem task, {
    required String title,
    String? note,
    TaskColor? color,
  }) => _write(() async {
    final row = await _tasks.getById(task.id);
    if (row == null ||
        row.title != task.title ||
        row.note != task.note ||
        row.color != task.color) {
      throw const DomainValidationException('任务内容已变化，请重新查看。');
    }
    await _tasks.updateTask(
      UpdateTaskInput(taskId: task.id, title: title, note: note, color: color),
    );
  });

  @override
  Future<void> changeStatus(TaskItem task, TaskStatus status) =>
      _write(() async {
        final row = await _tasks.getById(task.id);
        if (row == null || !row.hasSameSchedulingState(task)) {
          throw const DomainValidationException('任务安排已变化，请重新查看。');
        }
        if (row.planRevisionId != null) {
          throw const DomainValidationException('此任务已有关联历史，请在支持记录历史的版本中更改状态。');
        }
        await _tasks.setTaskStatus(
          taskId: task.id,
          status: status,
          checkScheduleOverlap: true,
        );
      });

  @override
  Future<void> deleteTask(TaskItem task) => _write(() async {
    final row = await _tasks.getById(task.id);
    if (row == null ||
        row.copyWith(notifiedAtUtcMs: task.notifiedAtUtcMs) != task) {
      throw const DomainValidationException('任务已变化，请重新查看后再删除。');
    }
    await _tasks.softDeleteTask(task.id);
  });

  @override
  Future<Map<String, dynamic>> exportBackup() => _db.transaction(() async {
    await requireOfflinePlanning(_db);
    return _export(_db);
  });

  @override
  Future<int> restore(Map<String, dynamic> payload) =>
      _write(() => _restore(_db, payload));
}
