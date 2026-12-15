import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/period_key_utils.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/models/task_color.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_parent.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/backup_validator_service.dart';
import '../../domain/services/task_lifecycle_service.dart';
import '../../domain/services/task_relation_service.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import 'planning_journal.dart';
import 'planning_transaction.dart';

/// Drift/SQLite implementation of [TaskRepository].
class LocalTaskRepository implements TaskRepository {
  LocalTaskRepository(
    this._db, {
    this.relationService = const TaskRelationService(),
    this.lifecycleService = const TaskLifecycleService(),
    this.backupValidator = const BackupValidatorService(),
    String Function()? idGenerator,
    DateTime Function()? clockUtc,
  }) : _idGenerator = idGenerator ?? _defaultUuidV7,
       _clockUtc = clockUtc ?? _defaultUtcNow;

  static const Uuid _uuid = Uuid();
  static String _defaultUuidV7() => _uuid.v7();
  static DateTime _defaultUtcNow() => DateTime.now().toUtc();

  final AppDatabase _db;
  late final _journal = PlanningJournal(_db);
  final TaskRelationService relationService;
  final TaskLifecycleService lifecycleService;
  final BackupValidatorService backupValidator;
  final String Function() _idGenerator;
  final DateTime Function() _clockUtc;

  @override
  Stream<List<TaskItem>> watchByPeriod(
    Granularity granularity,
    String periodKey,
  ) {
    lifecycleService.validatePeriodKey(periodKey, granularity);
    return _periodQuery(
      granularity,
      periodKey,
    ).watch().map((List<TaskRow> rows) => rows.map(taskFromRow).toList());
  }

  @override
  Future<List<TaskItem>> getByPeriod(
    Granularity granularity,
    String periodKey,
  ) async {
    lifecycleService.validatePeriodKey(periodKey, granularity);
    final List<TaskRow> rows = await _periodQuery(granularity, periodKey).get();
    return rows.map(taskFromRow).toList();
  }

  @override
  Future<TaskItem?> getById(String id, {bool includeDeleted = false}) async {
    final SimpleSelectStatement<$TasksTable, TaskRow> query =
        _db.select(_db.tasks)..where(($TasksTable t) {
          final Expression<bool> byId = t.id.equals(id);
          return includeDeleted ? byId : byId & t.deletedAt.isNull();
        });
    final TaskRow? row = await query.getSingleOrNull();
    return row == null ? null : taskFromRow(row);
  }

  @override
  Stream<List<TaskItem>> watchAllLive() {
    return _allLiveQuery().watch().map(
      (List<TaskRow> rows) => rows.map(taskFromRow).toList(),
    );
  }

  @override
  Future<List<TaskItem>> getAllLive() async {
    final List<TaskRow> rows = await _allLiveQuery().get();
    return rows.map(taskFromRow).toList();
  }

  @override
  Stream<List<TaskItem>> watchOverdueDayTasks(DateTime localToday) {
    return _overdueDayQuery(localToday)
        .watch()
        .map((List<TaskRow> rows) => rows.map(taskFromRow).toList());
  }

  @override
  Future<List<TaskItem>> getOverdueDayTasks(DateTime localToday) async {
    final List<TaskRow> rows = await _overdueDayQuery(localToday).get();
    return rows.map(taskFromRow).toList();
  }

  @override
  Future<List<TaskItem>> getPendingReminderCandidates(DateTime localNow) async {
    final String todayKey = PeriodKeyUtils.formatDayKey(localNow);
    final String yesterdayKey = PeriodKeyUtils.shiftDayKey(todayKey, -1);

    final SimpleSelectStatement<$TasksTable, TaskRow> query =
        _db.select(_db.tasks)
          ..where(
            ($TasksTable t) =>
                t.deletedAt.isNull() &
                t.granularity.equals(Granularity.day.dbValue) &
                t.status.equals(TaskStatus.todo.dbValue) &
                t.startMinute.isNotNull() &
                t.endMinute.isNotNull() &
                t.remindOffsetMinutes.isNotNull() &
                t.notifiedAt.isNull() &
                t.periodKey.isBiggerOrEqualValue(yesterdayKey),
          )
          ..orderBy(<OrderingTerm Function($TasksTable)>[
            ($TasksTable t) => OrderingTerm.asc(t.periodKey),
            ($TasksTable t) => OrderingTerm.asc(t.startMinute),
            ($TasksTable t) => OrderingTerm.asc(t.id),
          ]);

    final List<TaskRow> rows = await query.get();
    return rows.map(taskFromRow).toList();
  }

  @override
  Future<TaskItem> createTask(
    CreateTaskInput input, {
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  }) {
    return planningWrite(_db, () async {
      final String title = lifecycleService.validateAndNormalizeTitle(
        input.title,
      );
      lifecycleService.validatePeriodKey(input.periodKey, input.granularity);
      lifecycleService.validateSchedule(
        granularity: input.granularity,
        startMinute: input.startMinute,
        endMinute: input.endMinute,
        remindOffsetMinutes: input.remindOffsetMinutes,
      );

      final attribution = input.parent;
      if (attribution.goalId case final goalId?) {
        await _requireAvailableGoal(goalId);
      }
      if (input.parentId != null) {
        final TaskItem? parent = await getById(
          input.parentId!,
          includeDeleted: true,
        );
        relationService.validateParentAttachment(
          childGranularity: input.granularity,
          parent: parent,
        );
      }

      final double sortOrder = await _nextTailSortOrder(
        input.granularity,
        input.periodKey,
      );
      final int nowMs = _clockUtc().toUtc().millisecondsSinceEpoch;

      final TaskItem created = TaskItem(
        id: _idGenerator(),
        title: title,
        note: input.note,
        color: input.color,
        parentId: input.parentId,
        goalId: attribution.goalId,
        granularity: input.granularity,
        periodKey: input.periodKey,
        originalPeriodKey: input.periodKey,
        deferCount: 0,
        startMinute: input.startMinute,
        endMinute: input.endMinute,
        remindOffsetMinutes: input.remindOffsetMinutes,
        notifiedAtUtcMs: null,
        status: TaskStatus.todo,
        sortOrder: sortOrder,
        createdAtUtcMs: nowMs,
        updatedAtUtcMs: nowMs,
        completedAtUtcMs: null,
        deletedAtUtcMs: null,
      );

      if (checkScheduleOverlap) {
        await validateScheduleOverlap(created, overlapApproval);
      }
      await _db.into(_db.tasks).insert(taskToInsert(created));
      return _journal.append(null, created);
    });
  }

  @override
  Future<TaskItem> updateTask(
    UpdateTaskInput input, {
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  }) {
    return planningWrite(_db, () async {
      final TaskItem existing = await _requireLiveTask(input.taskId);
      final Object? expectedParentId = input.expectedParentId;
      if ((input.expectedParent != null &&
              existing.parent != input.expectedParent) ||
          (!identical(expectedParentId, unsetField) &&
              (existing.parentId != expectedParentId ||
                  existing.goalId != null))) {
        throw const DomainValidationException('上级目标已变化，请重新查看后再操作。');
      }
      final TaskItem? expectedSchedule = input.expectedSchedule;
      if (expectedSchedule != null &&
          !existing.hasSameSchedulingState(expectedSchedule)) {
        throw const DomainValidationException('任务排期或状态已变化，请重新查看后再操作。');
      }

      final String nextTitle = input.title == null
          ? existing.title
          : lifecycleService.validateAndNormalizeTitle(input.title!);

      final String? nextNote = identical(input.note, unsetField)
          ? existing.note
          : input.note as String?;

      final Object? colorInput = input.color;
      final TaskColor? nextColor;
      if (identical(colorInput, unsetField)) {
        nextColor = existing.color;
      } else if (colorInput == null || colorInput is TaskColor) {
        nextColor = colorInput as TaskColor?;
      } else {
        throw const DomainValidationException('任务色标无效。');
      }

      if (input.parent != null && !identical(input.parentId, unsetField)) {
        throw const InvalidParentRelationException('上级不能重复指定。');
      }
      final TaskParent attribution =
          input.parent ??
          (identical(input.parentId, unsetField)
              ? existing.parent
              : TaskParent.fromIds(parentId: input.parentId as String?));
      final String? nextParentId = attribution.taskId;
      if (attribution.goalId != null && attribution.goalId != existing.goalId) {
        await _requireAvailableGoal(attribution.goalId!);
      }

      if (nextParentId != null && nextParentId != existing.parentId) {
        final TaskItem? parent = await getById(
          nextParentId,
          includeDeleted: true,
        );
        relationService.validateParentAttachment(
          childGranularity: existing.granularity,
          childId: existing.id,
          parent: parent,
        );
      }

      final String nextPeriodKey = input.periodKey ?? existing.periodKey;
      lifecycleService.validatePeriodKey(nextPeriodKey, existing.granularity);

      final bool explicitlyClearedRange =
          !identical(input.startMinute, unsetField) &&
          !identical(input.endMinute, unsetField) &&
          input.startMinute == null &&
          input.endMinute == null &&
          identical(input.remindOffsetMinutes, unsetField);

      final int? nextStartMinute;
      final int? nextEndMinute;
      final int? nextRemindOffsetMinutes;
      if (input.clearSchedule || explicitlyClearedRange) {
        nextStartMinute = null;
        nextEndMinute = null;
        nextRemindOffsetMinutes = null;
      } else {
        nextStartMinute = identical(input.startMinute, unsetField)
            ? existing.startMinute
            : input.startMinute as int?;
        nextEndMinute = identical(input.endMinute, unsetField)
            ? existing.endMinute
            : input.endMinute as int?;
        nextRemindOffsetMinutes =
            identical(input.remindOffsetMinutes, unsetField)
            ? existing.remindOffsetMinutes
            : input.remindOffsetMinutes as int?;
      }

      lifecycleService.validateSchedule(
        granularity: existing.granularity,
        startMinute: nextStartMinute,
        endMinute: nextEndMinute,
        remindOffsetMinutes: nextRemindOffsetMinutes,
      );

      final bool resetNotification =
          input.clearSchedule ||
          lifecycleService.shouldResetNotification(
            before: existing,
            nextPeriodKey: nextPeriodKey,
            nextStartMinute: nextStartMinute,
            nextRemindOffsetMinutes: nextRemindOffsetMinutes,
          );

      final int nowMs = _clockUtc().toUtc().millisecondsSinceEpoch;
      final TaskItem updated = existing.copyWith(
        title: nextTitle,
        note: nextNote,
        color: nextColor,
        parentId: nextParentId,
        goalId: attribution.goalId,
        periodKey: nextPeriodKey,
        startMinute: nextStartMinute,
        endMinute: nextEndMinute,
        remindOffsetMinutes: nextRemindOffsetMinutes,
        notifiedAtUtcMs: resetNotification ? null : existing.notifiedAtUtcMs,
        updatedAtUtcMs: nowMs,
      );

      if (updated.copyWith(updatedAtUtcMs: existing.updatedAtUtcMs) ==
          existing) {
        return existing;
      }
      if (checkScheduleOverlap &&
          (overlapApproval != null ||
              updated.periodKey != existing.periodKey ||
              updated.startMinute != existing.startMinute ||
              updated.endMinute != existing.endMinute)) {
        await validateScheduleOverlap(updated, overlapApproval);
      }
      await (_db.update(
        _db.tasks,
      )..where(($TasksTable t) => t.id.equals(existing.id))).write(
        TasksCompanion(
          title: Value<String>(updated.title),
          note: Value<String?>(updated.note),
          colorKey: Value<String?>(updated.color?.key),
          parentId: Value<String?>(updated.parentId),
          goalId: Value<String?>(updated.goalId),
          periodKey: Value<String>(updated.periodKey),
          startMinute: Value<int?>(updated.startMinute),
          endMinute: Value<int?>(updated.endMinute),
          remindOffsetMinutes: Value<int?>(updated.remindOffsetMinutes),
          notifiedAt: Value<int?>(updated.notifiedAtUtcMs),
          updatedAt: Value<int>(updated.updatedAtUtcMs),
        ),
      );
      return _journal.append(existing, updated);
    });
  }

  @override
  Future<TaskItem> deferTask({
    required String taskId,
    required String targetPeriodKey,
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  }) {
    return planningWrite(_db, () async {
      final TaskItem existing = await _requireLiveTask(taskId);
      final double targetSortOrder = await _nextTailSortOrder(
        existing.granularity,
        targetPeriodKey,
      );
      final TaskItem deferred = lifecycleService.prepareDefer(
        existing,
        targetPeriodKey: targetPeriodKey,
        targetSortOrder: targetSortOrder,
        nowUtc: _clockUtc(),
      );

      if (checkScheduleOverlap) {
        await validateScheduleOverlap(deferred, overlapApproval);
      }
      await (_db.update(
        _db.tasks,
      )..where(($TasksTable t) => t.id.equals(existing.id))).write(
        TasksCompanion(
          periodKey: Value<String>(deferred.periodKey),
          deferCount: Value<int>(deferred.deferCount),
          sortOrder: Value<double>(deferred.sortOrder),
          notifiedAt: const Value<int?>(null),
          updatedAt: Value<int>(deferred.updatedAtUtcMs),
        ),
      );
      return _journal.append(existing, deferred);
    });
  }

  @override
  Future<TaskItem> setTaskStatus({
    required String taskId,
    required TaskStatus status,
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  }) {
    return planningWrite(_db, () async {
      final TaskItem existing = await _requireLiveTask(taskId);
      if (existing.status == status) return existing;
      final TaskItem updated = lifecycleService.prepareStatusChange(
        existing,
        newStatus: status,
        nowUtc: _clockUtc(),
      );

      if (checkScheduleOverlap &&
          (overlapApproval != null ||
              (existing.isCancelled && !updated.isCancelled))) {
        await validateScheduleOverlap(updated, overlapApproval);
      }
      await (_db.update(
        _db.tasks,
      )..where(($TasksTable t) => t.id.equals(existing.id))).write(
        TasksCompanion(
          status: Value<int>(updated.status.dbValue),
          completedAt: Value<int?>(updated.completedAtUtcMs),
          updatedAt: Value<int>(updated.updatedAtUtcMs),
        ),
      );
      return _journal.append(existing, updated);
    });
  }

  @override
  Future<TaskItem> reparentTask({
    required String taskId,
    required String? newParentId,
  }) {
    return updateTask(UpdateTaskInput(taskId: taskId, parentId: newParentId));
  }

  @override
  Future<TaskItem> reorderTask({
    required String taskId,
    double? beforeSortOrder,
    double? afterSortOrder,
  }) {
    return planningWrite(_db, () async {
      final TaskItem existing = await _requireLiveTask(taskId);
      final int nowMs = _clockUtc().toUtc().millisecondsSinceEpoch;
      final SortOrderCalculation calc = lifecycleService.computeSortOrder(
        before: beforeSortOrder,
        after: afterSortOrder,
      );

      if (!calc.needsRebalance) {
        await (_db.update(
          _db.tasks,
        )..where(($TasksTable t) => t.id.equals(existing.id))).write(
          TasksCompanion(
            sortOrder: Value<double>(calc.sortOrder),
            updatedAt: Value<int>(nowMs),
          ),
        );
        return existing.copyWith(
          sortOrder: calc.sortOrder,
          updatedAtUtcMs: nowMs,
        );
      }

      // Precision exhausted: rebalance the whole period cleanly inside this
      // transaction while placing the moved task at the requested boundary.
      final List<TaskItem> periodTasks = await getByPeriod(
        existing.granularity,
        existing.periodKey,
      );
      final List<TaskItem> others = periodTasks
          .where((TaskItem t) => t.id != existing.id)
          .toList();

      int insertIndex = others.length;
      if (beforeSortOrder == null && afterSortOrder != null) {
        insertIndex = 0;
      } else if (beforeSortOrder != null) {
        insertIndex = 0;
        for (int i = 0; i < others.length; i++) {
          if (others[i].sortOrder <= beforeSortOrder) {
            insertIndex = i + 1;
          } else {
            break;
          }
        }
      }

      others.insert(insertIndex, existing);

      late TaskItem movedUpdated;
      for (int i = 0; i < others.length; i++) {
        final double newWeight = (i + 1) * TaskLifecycleService.sortOrderStep;
        final TaskItem item = others[i];
        final bool isMoved = item.id == existing.id;
        final bool weightChanged = item.sortOrder != newWeight;
        if (isMoved || weightChanged) {
          await (_db.update(
            _db.tasks,
          )..where(($TasksTable t) => t.id.equals(item.id))).write(
            TasksCompanion(
              sortOrder: Value<double>(newWeight),
              updatedAt: Value<int>(nowMs),
            ),
          );
        }
        if (isMoved) {
          movedUpdated = item.copyWith(
            sortOrder: newWeight,
            updatedAtUtcMs: nowMs,
          );
        }
      }
      return movedUpdated;
    });
  }

  @override
  Future<TaskItem> copyTaskToPeriod({
    required String sourceTaskId,
    required String targetPeriodKey,
    bool checkScheduleOverlap = false,
    ScheduleOverlapApproval? overlapApproval,
  }) {
    return planningWrite(_db, () async {
      final TaskItem source = await _requireLiveTask(sourceTaskId);
      bool keepParentId = false;
      if (source.goalId case final goalId?) {
        await _requireAvailableGoal(goalId);
        keepParentId = true;
      }
      if (source.parentId != null) {
        final TaskItem? parent = await getById(source.parentId!);
        if (parent != null &&
            !parent.isDeleted &&
            parent.granularity.canBeParentOf(source.granularity)) {
          keepParentId = true;
        }
      }

      final double targetSortOrder = await _nextTailSortOrder(
        source.granularity,
        targetPeriodKey,
      );
      final TaskItem copied = lifecycleService.prepareCopy(
        source,
        newId: _idGenerator(),
        targetPeriodKey: targetPeriodKey,
        targetSortOrder: targetSortOrder,
        keepParentId: keepParentId,
        nowUtc: _clockUtc(),
      );

      if (checkScheduleOverlap) {
        await validateScheduleOverlap(copied, overlapApproval);
      }
      await _db.into(_db.tasks).insert(taskToInsert(copied));
      return _journal.append(null, copied, action: 'copy');
    });
  }

  @override
  Future<int> countDirectLiveChildren(String parentId) async {
    final Expression<int> countExpr = _db.tasks.id.count();
    final JoinedSelectStatement<$TasksTable, TaskRow> query =
        _db.selectOnly(_db.tasks)
          ..addColumns(<Expression<Object>>[countExpr])
          ..where(
            _db.tasks.deletedAt.isNull() & _db.tasks.parentId.equals(parentId),
          );
    final TypedResult row = await query.getSingle();
    return row.read(countExpr) ?? 0;
  }

  @override
  Future<int> softDeleteTask(String taskId) {
    return planningWrite(_db, () async {
      final existing = await _requireLiveTask(taskId);
      final int nowMs = _clockUtc().toUtc().millisecondsSinceEpoch;
      final operation = await hasPlanningData(_db) ? _uuid.v7() : null;
      if (operation != null) {
        await requirePlanningScope(_db);
        final children =
            await (_db.select(_db.tasks)..where(
                  (t) => t.deletedAt.isNull() & t.parentId.equals(taskId),
                ))
                .get();
        await _journal.recordDetachment(
          children.map(taskFromRow),
          operation,
          nowMs,
        );
      }

      final int detachedCount =
          await (_db.update(_db.tasks)..where(
                ($TasksTable t) =>
                    t.deletedAt.isNull() & t.parentId.equals(taskId),
              ))
              .write(
                TasksCompanion(
                  parentId: const Value<String?>(null),
                  updatedAt: Value<int>(nowMs),
                ),
              );

      await (_db.update(
        _db.tasks,
      )..where(($TasksTable t) => t.id.equals(taskId))).write(
        TasksCompanion(
          deletedAt: Value<int?>(nowMs),
          updatedAt: Value<int>(nowMs),
        ),
      );

      if (operation != null) {
        await _journal.append(
          existing,
          existing.copyWith(deletedAtUtcMs: nowMs, updatedAtUtcMs: nowMs),
          operationId: operation,
        );
      }
      return detachedCount;
    });
  }

  @override
  Future<bool> markNotifiedIfScheduleMatches({
    required String taskId,
    required String expectedPeriodKey,
    required int expectedStartMinute,
    required int expectedRemindOffsetMinutes,
    required DateTime notifiedAtUtc,
  }) {
    return _db.transaction(() async {
      final int notifiedMs = notifiedAtUtc.toUtc().millisecondsSinceEpoch;
      final int affected =
          await (_db.update(_db.tasks)..where(
                ($TasksTable t) =>
                    t.id.equals(taskId) &
                    t.deletedAt.isNull() &
                    t.status.equals(TaskStatus.todo.dbValue) &
                    t.periodKey.equals(expectedPeriodKey) &
                    t.startMinute.equals(expectedStartMinute) &
                    t.remindOffsetMinutes.equals(expectedRemindOffsetMinutes) &
                    t.notifiedAt.isNull(),
              ))
              .write(
                // Intentionally writes ONLY `notified_at` and NEVER touches `updated_at`.
                TasksCompanion(notifiedAt: Value<int?>(notifiedMs)),
              );
      return affected == 1;
    });
  }

  @override
  Future<Map<String, dynamic>> exportBackupPayload() async {
    if (await hasPlanningData(_db)) {
      throw const BackupValidationException('请从本地规划工作区导出完整备份。');
    }
    final List<TaskRow> allRows = await _db.select(_db.tasks).get();
    final List<TaskItem> items = allRows.map(taskFromRow).toList();
    return backupValidator.serializeBackup(items);
  }

  @override
  Future<int> restoreFromBackupPayload(Map<String, dynamic> payload) {
    return _db.transaction(() async {
      final Expression<int> countExpr = _db.tasks.id.count();
      final JoinedSelectStatement<$TasksTable, TaskRow> countQuery =
          _db.selectOnly(_db.tasks)
            ..addColumns(<Expression<Object>>[countExpr]);
      final int existingRowCount =
          (await countQuery.getSingle()).read(countExpr) ?? 0;

      if (existingRowCount > 0 || await hasPlanningData(_db)) {
        throw const RestoreNotAllowedException();
      }

      // Returns records sorted by `granularity DESC` (`YEAR -> MONTH -> WEEK -> DAY`)
      // so parents are guaranteed to be inserted before children with FK ON.
      final List<TaskItem> sortedTasks = backupValidator
          .parseAndValidateForRestore(payload);

      await _db.batch((Batch batch) {
        batch.insertAll(_db.tasks, sortedTasks.map(taskToInsert).toList());
      });

      return sortedTasks.length;
    });
  }

  Future<void> _requireAvailableGoal(String goalId) async {
    await requirePlanningScope(_db);
    final goal = await (_db.select(
      _db.longTermGoals,
    )..where((row) => row.id.equals(goalId))).getSingleOrNull();
    if (goal == null || goal.deletedAt != null || goal.archivedAt != null) {
      throw const InvalidParentRelationException('长期目标不存在、已删除或已归档，请重新选择。');
    }
  }

  Future<TaskItem> _requireLiveTask(String taskId) async {
    final TaskItem? task = await getById(taskId);
    if (task == null) {
      throw TaskNotFoundException(taskId);
    }
    return task;
  }

  Future<void> validateScheduleOverlap(
    TaskItem candidate,
    ScheduleOverlapApproval? approval, {
    List<ScheduleOverlapApproval> batchApprovals = const [],
  }) async {
    if (approval != null && !approval.matchesSchedule(candidate)) {
      throw const DomainValidationException('待保存的排期已变化，请重新查看后再操作。');
    }
    final int? start = candidate.startMinute;
    final int? end = candidate.endMinute;
    if (candidate.granularity != Granularity.day ||
        candidate.isCancelled ||
        start == null ||
        end == null) {
      return;
    }
    final SimpleSelectStatement<$TasksTable, TaskRow> overlaps =
        _db.select(_db.tasks)
          ..where(
            ($TasksTable t) =>
                t.deletedAt.isNull() &
                t.granularity.equals(Granularity.day.dbValue) &
                t.periodKey.equals(candidate.periodKey) &
                t.id.equals(candidate.id).not() &
                t.status.equals(TaskStatus.cancelled.dbValue).not() &
                t.startMinute.isSmallerThanValue(end) &
                t.endMinute.isBiggerThanValue(start),
          )
          ..orderBy(<OrderingTerm Function($TasksTable)>[
            ($TasksTable t) => OrderingTerm.asc(t.startMinute),
            ($TasksTable t) => OrderingTerm.asc(t.endMinute),
            ($TasksTable t) => OrderingTerm.asc(t.id),
          ]);
    final List<TaskItem> conflicts = (await overlaps.get())
        .map(taskFromRow)
        .toList();
    if (conflicts.isEmpty ||
        (approval?.includesConflicts(conflicts) ?? false) ||
        batchApprovals.any(
          (a) => a.matchesSchedule(candidate) && a.includesConflicts(conflicts),
        )) {
      return;
    }
    throw ScheduleOverlapException(
      periodKey: candidate.periodKey,
      startMinute: start,
      endMinute: end,
      conflicts: conflicts,
    );
  }

  Future<double> _nextTailSortOrder(
    Granularity granularity,
    String periodKey,
  ) async {
    final Expression<double> maxExpr = _db.tasks.sortOrder.max();
    final JoinedSelectStatement<$TasksTable, TaskRow> query =
        _db.selectOnly(_db.tasks)
          ..addColumns(<Expression<Object>>[maxExpr])
          ..where(
            _db.tasks.deletedAt.isNull() &
                _db.tasks.granularity.equals(granularity.dbValue) &
                _db.tasks.periodKey.equals(periodKey),
          );
    final TypedResult row = await query.getSingle();
    final double? maxVal = row.read(maxExpr);
    if (maxVal == null) {
      return TaskLifecycleService.sortOrderStep;
    }
    return maxVal + TaskLifecycleService.sortOrderStep;
  }

  SimpleSelectStatement<$TasksTable, TaskRow> _periodQuery(
    Granularity granularity,
    String periodKey,
  ) {
    return _db.select(_db.tasks)
      ..where(
        ($TasksTable t) =>
            t.deletedAt.isNull() &
            t.granularity.equals(granularity.dbValue) &
            t.periodKey.equals(periodKey),
      )
      ..orderBy(<OrderingTerm Function($TasksTable)>[
        ($TasksTable t) => OrderingTerm.asc(t.sortOrder),
        ($TasksTable t) => OrderingTerm.asc(t.createdAt),
        ($TasksTable t) => OrderingTerm.asc(t.id),
      ]);
  }

  SimpleSelectStatement<$TasksTable, TaskRow> _allLiveQuery() {
    return _db.select(_db.tasks)
      ..where(($TasksTable t) => t.deletedAt.isNull())
      ..orderBy(<OrderingTerm Function($TasksTable)>[
        ($TasksTable t) => OrderingTerm.desc(t.granularity),
        ($TasksTable t) => OrderingTerm.asc(t.periodKey),
        ($TasksTable t) => OrderingTerm.asc(t.sortOrder),
        ($TasksTable t) => OrderingTerm.asc(t.createdAt),
        ($TasksTable t) => OrderingTerm.asc(t.id),
      ]);
  }

  SimpleSelectStatement<$TasksTable, TaskRow> _overdueDayQuery(
    DateTime localToday,
  ) {
    final String todayKey = PeriodKeyUtils.formatDayKey(localToday);
    return _db.select(_db.tasks)
      ..where(
        ($TasksTable t) =>
            t.deletedAt.isNull() &
            t.granularity.equals(Granularity.day.dbValue) &
            t.status.equals(TaskStatus.todo.dbValue) &
            t.periodKey.isSmallerThanValue(todayKey),
      )
      ..orderBy(<OrderingTerm Function($TasksTable)>[
        ($TasksTable t) => OrderingTerm.desc(t.periodKey),
        ($TasksTable t) => OrderingTerm.asc(t.sortOrder),
        ($TasksTable t) => OrderingTerm.asc(t.createdAt),
        ($TasksTable t) => OrderingTerm.asc(t.id),
      ]);
  }

  static TaskItem taskFromRow(TaskRow row) {
    return TaskItem(
      id: row.id,
      title: row.title,
      note: row.note,
      color: TaskColor.tryParse(row.colorKey),
      parentId: row.parentId,
      goalId: row.goalId,
      planRevisionId: row.planRevisionId,
      archivedAtUtcMs: row.archivedAt,
      granularity: Granularity.fromDbValue(row.granularity),
      periodKey: row.periodKey,
      originalPeriodKey: row.originalPeriodKey,
      deferCount: row.deferCount,
      startMinute: row.startMinute,
      endMinute: row.endMinute,
      remindOffsetMinutes: row.remindOffsetMinutes,
      notifiedAtUtcMs: row.notifiedAt,
      status: TaskStatus.fromDbValue(row.status),
      sortOrder: row.sortOrder,
      createdAtUtcMs: row.createdAt,
      updatedAtUtcMs: row.updatedAt,
      completedAtUtcMs: row.completedAt,
      deletedAtUtcMs: row.deletedAt,
    );
  }

  static TasksCompanion taskToInsert(TaskItem item) {
    return TasksCompanion.insert(
      id: item.id,
      title: item.title,
      note: Value<String?>(item.note),
      colorKey: Value<String?>(item.color?.key),
      parentId: Value<String?>(item.parentId),
      goalId: Value<String?>(item.goalId),
      planRevisionId: Value<String?>(item.planRevisionId),
      archivedAt: Value(item.archivedAtUtcMs),
      granularity: item.granularity.dbValue,
      periodKey: item.periodKey,
      originalPeriodKey: item.originalPeriodKey,
      deferCount: Value<int>(item.deferCount),
      startMinute: Value<int?>(item.startMinute),
      endMinute: Value<int?>(item.endMinute),
      remindOffsetMinutes: Value<int?>(item.remindOffsetMinutes),
      notifiedAt: Value<int?>(item.notifiedAtUtcMs),
      status: Value<int>(item.status.dbValue),
      sortOrder: Value<double>(item.sortOrder),
      createdAt: item.createdAtUtcMs,
      updatedAt: item.updatedAtUtcMs,
      completedAt: Value<int?>(item.completedAtUtcMs),
      deletedAt: Value<int?>(item.deletedAtUtcMs),
    );
  }
}
