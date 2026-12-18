import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/domain_exception.dart';
import '../../domain/models/plan_batch.dart';
import '../../domain/models/plan_event.dart';
import '../../domain/models/planning_edit.dart';
import '../../domain/models/planning_snapshot.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/models/task_color.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_parent.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/planning_repository.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/plan_change_service.dart';
import '../../domain/services/plan_history_service.dart';
import '../../domain/services/planning_backup_service.dart';
import '../../domain/services/planning_edit_service.dart';
import '../../domain/services/task_lifecycle_service.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import 'local_canvas_layout_repository.dart';
import 'local_task_repository.dart';
import 'planning_journal.dart';
import 'planning_transaction.dart';

part 'planning_batch_storage.dart';
part 'planning_edit_storage.dart';
part 'planning_storage.dart';

/// Offline and opted-in accounts use the same mutation boundary. A task uses the
/// same validators, notification rules and transactional deletes as the calendar.
class LocalPlanningRepository implements PlanningWorkspaceRepository {
  LocalPlanningRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _tasks = LocalTaskRepository(_db, clockUtc: clock);

  final AppDatabase _db;
  @override
  late final layouts = LocalCanvasLayoutRepository(_db);
  final LocalTaskRepository _tasks;
  final DateTime Function() _clock;
  static const _lifecycle = TaskLifecycleService();
  static const _uuid = Uuid();

  Future<T> _write<T>(Future<T> Function() action) =>
      planningWrite(_db, () async {
        await requirePlanningScope(_db);
        if (!await isPlanningAccount(_db)) await markLocalPlanning(_db);
        return action();
      });

  @override
  Future<PlanningSnapshot> load() => _db.transaction(() async {
    await requirePlanningScope(_db);
    return _snapshot(withHistory: true);
  });

  @override
  Future<PlanningSnapshot> loadCurrent() => _db.transaction(() async {
    await requirePlanningScope(_db);
    return _snapshot();
  });

  @override
  Stream<PlanningSnapshot> watchCurrent() => _db
      .customSelect('SELECT 1', readsFrom: {_db.tasks, _db.longTermGoals})
      .watch()
      .asyncMap((_) => loadCurrent());

  @override
  Stream<List<PlanRecord>> watchPeriods(Set<String>? periods) =>
      _watchPeriods(_db, periods);

  @override
  Future<PlanningSnapshot> loadHistory(String taskId) =>
      _db.transaction(() async {
        await requirePlanningScope(_db);
        final task = await _tasks.getById(taskId);
        final index = PlanPeriodIndex();
        final events = task == null
            ? const <PlanEvent>[]
            : (await (_db.select(
                _db.planEvents,
              )..where((row) => row.taskId.equals(taskId))).get()).map(
                (row) => PlanningJournal.read(row, task, index),
              );
        return const PlanHistoryService().snapshot(
          events: events,
          goals: const [],
          tasks: [?task],
          today: _clock().toLocal(),
          isLocal: true,
        );
      });

  Future<PlanningSnapshot> _snapshot({bool withHistory = false}) async {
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
    if (!withHistory) {
      return PlanningSnapshot(
        tasks: tasks,
        goals: goals.map(_goal),
        today: _clock().toLocal(),
        readOnly: false,
        isLocal: true,
      );
    }
    return const PlanHistoryService().snapshot(
      events: await _events(_db, tasks),
      tasks: tasks,
      goals: goals.map(_goal),
      today: _clock().toLocal(),
      isLocal: true,
      canRestore:
          tasks.isEmpty &&
          goals.isEmpty &&
          !await isPlanningAccount(_db) &&
          await _empty(_db),
    );
  }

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
    if (row == null || row.deletedAt != null || !goal.sameVersion(_goal(row))) {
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
        final children = await (_db.select(
          _db.tasks,
        )..where((t) => t.goalId.equals(goal.id) & t.deletedAt.isNull())).get();
        await PlanningJournal(_db).recordDetachment(
          children.map(LocalTaskRepository.taskFromRow),
          _uuid.v7(),
          now,
        );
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
  Future<TaskItem> createTask(
    CreateTaskInput input, {
    ScheduleOverlapApproval? approval,
  }) => _write(
    () => _tasks.createTask(
      input,
      checkScheduleOverlap: true,
      overlapApproval: approval,
    ),
  );

  @override
  Future<TaskItem> copyTask(
    TaskItem task,
    String period, {
    ScheduleOverlapApproval? approval,
  }) => _write(() async {
    final current = await _tasks.getById(task.id);
    if (current == null ||
        current.copyWith(notifiedAtUtcMs: task.notifiedAtUtcMs) != task) {
      throw const DomainValidationException('原任务已变化，请重新查看。');
    }
    return _tasks.copyTaskToPeriod(
      sourceTaskId: task.id,
      targetPeriodKey: period,
      checkScheduleOverlap: true,
      overlapApproval: approval,
    );
  });

  @override
  Future<void> schedule(
    TaskItem task,
    PlanSchedule schedule, {
    ScheduleOverlapApproval? approval,
  }) => _write(() async {
    await _tasks.updateTask(
      UpdateTaskInput(
        taskId: task.id,
        expectedSchedule: task,
        startMinute: schedule.start,
        endMinute: schedule.end,
        remindOffsetMinutes: schedule.remind,
      ),
      checkScheduleOverlap: true,
      overlapApproval: approval,
    );
  });

  @override
  Future<PlanReceipt?> apply(
    PlanBatch plan, {
    List<ScheduleOverlapApproval> approvals = const [],
  }) => _write(() => _applyBatch(plan, approvals));

  @override
  Future<void> undo(
    PlanReceipt receipt, {
    List<ScheduleOverlapApproval> approvals = const [],
  }) async {
    await reverse(receipt, approvals: approvals);
  }

  @override
  Future<PlanReceipt?> reverse(
    PlanReceipt receipt, {
    List<ScheduleOverlapApproval> approvals = const [],
  }) => _write(() => _undoBatch(receipt, approvals));

  @override
  Future<PlanReceipt?> applyEdit(
    PlanningEdit edit, {
    List<ScheduleOverlapApproval> approvals = const [],
  }) => _write(() => _applyEdit(edit, approvals));

  @override
  Future<PlanReceipt> editGoal(LongTermGoal goal, EditContent content) =>
      _write(() => _editGoal(goal, content));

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
    await requirePlanningScope(_db);
    return _export(_db);
  });

  @override
  Future<int> restore(Map<String, dynamic> payload) => _write(() async {
    await requireOfflinePlanning(_db);
    return _restore(_db, payload);
  });
}
