import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/domain_exception.dart';
import '../../domain/models/task_item.dart';
import '../../domain/repositories/account_sync_controller.dart';
import '../../domain/repositories/sync_backend.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/backup_validator_service.dart';
import '../local/app_database.dart';
import '../repositories/local_task_repository.dart';
import '../repositories/planning_drafts.dart';
import 'sync_record.dart';

/// Explicit data choices for the currently opened account database.
class SyncAccountActions {
  SyncAccountActions(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      _tasks = LocalTaskRepository(_db, clockUtc: clock);

  static const BackupValidatorService _backup = BackupValidatorService();
  static const String _importMarker = 'offline_import_v1';
  static const String _importConflict = 'offline_import_task';

  final AppDatabase _db;
  final DateTime Function() _clock;
  final TaskRepository _tasks;

  /// Copies a complete V1-format offline backup once per account database.
  /// [beforeImport] may save the snapshot externally before any rows change.
  Future<int> importOfflineBackup(
    Map<String, dynamic> payload, {
    Future<void> Function()? beforeImport,
  }) => _db.transaction(() async {
    if (await _readMeta('account_id') == null) {
      throw const DomainValidationException('请先打开在线账号的任务库。');
    }
    if (await _readMeta(_importMarker) != null) return 0;

    final List<TaskItem> tasks = _backup.parseAndValidateForRestore(payload);
    await beforeImport?.call();
    int imported = 0;
    for (final TaskItem offline in tasks) {
      final TaskItem? online = await _tasks.getById(
        offline.id,
        includeDeleted: true,
      );
      if (online != null) {
        if (offline !=
            online.copyWith(
              notifiedAtUtcMs: null,
              updatedAtUtcMs: offline.updatedAtUtcMs,
            )) {
          await _saveImportConflict(offline, online);
        }
        continue;
      }
      final TaskItem? parent = await _parentFor(
        offline,
        allowDeleted: offline.isDeleted,
      );
      final SyncJson row = _taskSnapshot(
        offline.copyWith(parentId: parent?.id),
      );
      await _db.into(_db.tasks).insert(toTaskCompanion(row, null, dirty: true));
      imported++;
    }
    await _db
        .into(_db.syncMeta)
        .insert(
          SyncMetaCompanion.insert(
            key: _importMarker,
            value: _nowMs.toString(),
          ),
        );
    return imported;
  });

  Future<List<SyncConflictItem>> conflicts() async {
    final List<SyncConflictRow> rows =
        await (_db.select(_db.syncConflicts)
              ..where(
                ($SyncConflictsTable t) =>
                    t.resolvedAt.isNull() &
                    t.fieldName.isIn(PlanningDrafts.fields).not(),
              )
              ..orderBy(<OrderingTerm Function($SyncConflictsTable)>[
                ($SyncConflictsTable t) => OrderingTerm.desc(t.createdAt),
                ($SyncConflictsTable t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    return rows
        .map(
          (SyncConflictRow row) => SyncConflictItem(
            id: row.id,
            taskId: row.taskId,
            field: row.fieldName,
            localValue: row.localValue,
            remoteValue: row.remoteValue,
            createdAt: row.createdAt,
          ),
        )
        .toList(growable: false);
  }

  /// Applies a selected copy as a normal business edit, or hides a reviewed
  /// entry while retaining its stored values.
  Future<void> resolveConflict(String id, {required bool restore}) =>
      _db.transaction(() async {
        final SyncConflictRow? conflict =
            await (_db.select(_db.syncConflicts)..where(
                  ($SyncConflictsTable t) =>
                      t.id.equals(id) &
                      t.resolvedAt.isNull() &
                      t.fieldName.isIn(PlanningDrafts.fields).not(),
                ))
                .getSingleOrNull();
        if (conflict == null) return;
        if (restore) await _restore(conflict);
        await (_db.update(_db.syncConflicts)
              ..where(($SyncConflictsTable t) => t.id.equals(id)))
            .write(SyncConflictsCompanion(resolvedAt: Value<int>(_nowMs)));
      });

  Future<void> _restore(SyncConflictRow conflict) async {
    switch (conflict.fieldName) {
      case 'title':
      case 'note':
        final String? taskId = conflict.taskId;
        if (taskId == null || await _tasks.getById(taskId) == null) {
          throw const DomainValidationException('原任务已删除。你可以复制此处保存的文本。');
        }
        if (conflict.fieldName == 'title') {
          final String? title = conflict.localValue;
          if (title == null || title.trim().isEmpty) {
            throw const DomainValidationException('此副本中没有可恢复的标题。');
          }
          await _tasks.updateTask(
            UpdateTaskInput(taskId: taskId, title: title),
          );
        } else {
          await _tasks.updateTask(
            UpdateTaskInput(taskId: taskId, note: conflict.localValue),
          );
        }
      case _importConflict:
        await _recoverImportedTask(conflict.localValue);
      default:
        throw const DomainValidationException('请复制保存的内容，再手动编辑任务或设置。');
    }
  }

  Future<void> _recoverImportedTask(String? value) async {
    if (value == null) {
      throw const DomainValidationException('此条记录中没有可恢复的任务副本。');
    }
    final SyncJson snapshot = decodeObject(value);
    final String? parentId = snapshot['parent_id'] as String?;
    // A single snapshot has no included parents. Validate its fields first,
    // then resolve the saved parent against the active account.
    final TaskItem offline = _backup
        .parseAndValidateForRestore(<String, dynamic>{
          'format_version': BackupValidatorService.currentFormatVersion,
          'tasks': <SyncJson>[
            <String, Object?>{...snapshot, 'parent_id': null},
          ],
        })
        .single
        .copyWith(parentId: parentId);
    if (offline.isDeleted) {
      throw const DomainValidationException('此副本是删除历史。你可以复制原始记录。');
    }
    final TaskItem? parent = await _parentFor(offline, allowDeleted: false);
    await _tasks.createTask(
      CreateTaskInput(
        title: offline.title,
        note: offline.note,
        color: offline.color,
        parentId: parent?.id,
        granularity: offline.granularity,
        periodKey: offline.periodKey,
        startMinute: offline.startMinute,
        endMinute: offline.endMinute,
        remindOffsetMinutes: offline.remindOffsetMinutes,
      ),
    );
  }

  Future<void> _saveImportConflict(TaskItem offline, TaskItem online) async {
    await _db
        .into(_db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            id: const Uuid().v7(),
            taskId: Value<String>(offline.id),
            fieldName: _importConflict,
            localValue: Value<String>(jsonEncode(_taskSnapshot(offline))),
            remoteValue: Value<String>(jsonEncode(_taskSnapshot(online))),
            createdAt: _nowMs,
          ),
        );
  }

  Future<TaskItem?> _parentFor(
    TaskItem task, {
    required bool allowDeleted,
  }) async {
    final String? parentId = task.parentId;
    if (parentId == null) return null;
    final TaskItem? parent = await _tasks.getById(
      parentId,
      includeDeleted: allowDeleted,
    );
    return parent != null && parent.granularity.canBeParentOf(task.granularity)
        ? parent
        : null;
  }

  Future<String?> _readMeta(String key) async => (await (_db.select(
    _db.syncMeta,
  )..where(($SyncMetaTable t) => t.key.equals(key))).getSingleOrNull())?.value;

  SyncJson _taskSnapshot(TaskItem task) =>
      readObjects(_backup.serializeBackup(<TaskItem>[task])['tasks']).single;

  int get _nowMs => _clock().millisecondsSinceEpoch;
}
