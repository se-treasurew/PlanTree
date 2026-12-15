import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/domain_exception.dart';
import '../../domain/models/plan_event.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_parent.dart';
import '../../domain/services/plan_history_service.dart';
import '../../domain/services/planning_backup_service.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';

/// A transaction-scoped participant. The caller writes the task in the same
/// transaction. Account/V2 writes, migrations, imports and notification
/// delivery never enter this journal.
class PlanningJournal {
  const PlanningJournal(this.db);
  final AppDatabase db;
  static const _uuid = Uuid();
  static const _backup = PlanningBackupService();
  static const _history = PlanHistoryService();

  Future<List<String>> path(TaskItem task, {bool forAttachment = false}) async {
    var parent = task.parent;
    final names = <String>[];
    while (!parent.isIndependent) {
      if (names.length >= 4) {
        throw const InvalidParentRelationException('任务的上级路径无效。');
      }
      if (parent.goalId case final id?) {
        final goal =
            await (db.select(db.longTermGoals)
                  ..where((g) => g.id.equals(id) & g.deletedAt.isNull()))
                .getSingleOrNull();
        if (goal == null || (forAttachment && goal.archivedAt != null)) {
          throw const InvalidParentRelationException('长期目标已归档或不存在，请重新选择。');
        }
        names.add(goal.title);
        break;
      }
      final row =
          await (db.select(db.tasks)..where(
                (t) => t.id.equals(parent.taskId!) & t.deletedAt.isNull(),
              ))
              .getSingleOrNull();
      if (row == null || (forAttachment && row.archivedAt != null)) {
        throw const InvalidParentRelationException('上级已归档或不存在，请重新选择。');
      }
      names.add(row.title);
      parent = TaskParent.fromIds(parentId: row.parentId, goalId: row.goalId);
    }
    return names.reversed.toList(growable: false);
  }

  // Capture the path while the original parent still exists, before the
  // caller detaches all direct children and marks the parent deleted.
  Future<void> recordDetachment(
    Iterable<TaskItem> children,
    String operationId,
    int now,
  ) async {
    List<String>? sharedPath;
    for (final task in children) {
      sharedPath ??= await path(task);
      await append(
        task,
        task.copyWith(parentId: null, goalId: null, updatedAtUtcMs: now),
        originalPath: sharedPath,
        destinationPath: const [],
        operationId: operationId,
      );
    }
  }

  Future<TaskItem> append(
    TaskItem? before,
    TaskItem after, {
    String? action,
    String? operationId,
    List<String>? originalPath,
    List<String>? destinationPath,
  }) async {
    if (operationId == null && !await hasPlanningData(db)) return after;
    if (operationId == null) await requireOfflinePlanning(db);
    final moving = before == null || before.parent != after.parent;
    final next = destinationPath ?? await path(after, forAttachment: moving);
    final original =
        originalPath ?? (before == null || !moving ? next : await path(before));
    final id = _uuid.v7();
    final event = _history.revision(
      id: id,
      operationId: operationId ?? id,
      before: before,
      after: after,
      path: original,
      nextPath: next,
      action: action,
      now: DateTime.fromMillisecondsSinceEpoch(
        after.updatedAtUtcMs,
        isUtc: true,
      ),
    );
    await db.into(db.planEvents).insert(insert(event));
    final count =
        await (db.update(db.tasks)..where(
              (t) =>
                  t.id.equals(after.id) &
                  (before?.planRevisionId == null
                      ? t.planRevisionId.isNull()
                      : t.planRevisionId.equals(before!.planRevisionId!)),
            ))
            .write(TasksCompanion(planRevisionId: Value(id)));
    if (count != 1) throw const DomainValidationException('计划已变化，请重新查看。');
    return after.copyWith(planRevisionId: id);
  }

  static PlanEventsCompanion insert(PlanEvent e) => PlanEventsCompanion.insert(
    id: e.id,
    taskId: e.taskId,
    previousId: Value(e.previousId),
    operationId: Value(e.operationId),
    action: e.action,
    occurredAt: e.occurredAtUtcMs,
    localDay: e.localDay,
    title: e.title,
    parentPath: jsonEncode(e.parentPath),
    afterTitle: Value(e.afterTitle),
    afterParentPath: Value(
      e.afterParentPath == null ? null : jsonEncode(e.afterParentPath),
    ),
    fromPeriod: e.fromPeriod,
    toPeriod: e.toPeriod,
    beforeSchedule: jsonEncode(_backup.scheduleJson(e.beforeSchedule)),
    afterSchedule: jsonEncode(_backup.scheduleJson(e.afterSchedule)),
    beforeStatus: e.beforeStatus.dbValue,
    afterStatus: e.afterStatus.dbValue,
    beforeArchivedAt: Value(e.beforeArchivedAt),
    afterArchivedAt: Value(e.afterArchivedAt),
  );

  static PlanEvent read(
    PlanEventRow row,
    TaskItem task,
    PlanPeriodIndex periods,
  ) => _backup.parseEvent(
    {
      'id': row.id,
      'task_id': row.taskId,
      'previous_id': row.previousId,
      'operation_id': row.operationId,
      'action': row.action,
      'occurred_at': row.occurredAt,
      'local_day': row.localDay,
      'title': row.title,
      'parent_path': jsonDecode(row.parentPath),
      'after_title': row.afterTitle,
      if (row.afterParentPath != null)
        'after_parent_path': jsonDecode(row.afterParentPath!),
      'from_period': row.fromPeriod,
      'to_period': row.toPeriod,
      'before_schedule': jsonDecode(row.beforeSchedule),
      'after_schedule': jsonDecode(row.afterSchedule),
      'before_status': row.beforeStatus,
      'after_status': row.afterStatus,
      'before_archived_at': row.beforeArchivedAt,
      'after_archived_at': row.afterArchivedAt,
    },
    task,
    periods: periods,
  );
}
