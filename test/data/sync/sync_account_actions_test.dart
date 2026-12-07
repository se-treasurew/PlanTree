import 'dart:convert';

import 'package:drift/drift.dart' show Batch, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';
import 'package:plantree/data/sync/sync_account_actions.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/services/backup_validator_service.dart';

void main() {
  late AppDatabase database;
  late LocalTaskRepository tasks;
  late SyncAccountActions actions;
  late DriftSyncBackend sync;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    tasks = LocalTaskRepository(database);
    actions = SyncAccountActions(database);
    sync = DriftSyncBackend(database);
    addTearDown(database.close);
  });

  test('imports parent-first once, preserves tombstones and retains UUID conflicts', () async {
    final TaskItem historicalParent = _task(
      'overlap',
      Granularity.year,
    ).copyWith(title: 'Online version', deletedAtUtcMs: 12);
    await tasks.restoreFromBackupPayload(_backup(<TaskItem>[historicalParent]));
    await sync.initializeAccount('account-A');
    final List<TaskItem> backup = <TaskItem>[
      _task('overlap', Granularity.year).copyWith(color: TaskColor.purple),
      _task('child-detached', Granularity.day, parent: 'overlap')
          .copyWith(color: TaskColor.orange),
      _task('other-parent', Granularity.month),
      _task(
        'other-history',
        Granularity.day,
        parent: 'other-parent',
      ).copyWith(deletedAtUtcMs: 12),
    ];
    int externalBackups = 0;
    Future<void> saveSnapshot() async => externalBackups++;

    expect(
      await actions.importOfflineBackup(
        _backup(backup),
        beforeImport: saveSnapshot,
      ),
      3,
    );
    expect(
      await actions.importOfflineBackup(
        _backup(backup),
        beforeImport: saveSnapshot,
      ),
      0,
    );
    expect(externalBackups, 1);
    expect(await sync.pendingCount(), 3);
    expect(await tasks.getById('overlap'), isNull);
    expect(
      (await tasks.getById('overlap', includeDeleted: true))?.title,
      'Online version',
    );
    expect((await tasks.getById('child-detached'))?.parentId, isNull);
    expect((await tasks.getById('child-detached'))?.color, TaskColor.orange);
    expect(
      (await tasks.getById('other-history', includeDeleted: true))?.parentId,
      'other-parent',
    );
    expect(await tasks.getById('other-history'), isNull);
    final SyncConflictItem conflict = (await actions.conflicts()).single;
    expect(conflict.field, 'offline_import_task');
    expect(conflict.taskId, 'overlap');
    expect(
      (jsonDecode(conflict.localValue!) as Map<String, dynamic>)['title'],
      'Task overlap',
    );
    expect(
      (jsonDecode(conflict.remoteValue!) as Map<String, dynamic>)['deleted_at'],
      12,
    );

    await actions.resolveConflict(conflict.id, restore: true);
    expect(await actions.conflicts(), isEmpty);
    expect(await tasks.getById('overlap'), isNull);
    final TaskItem recovered = (await tasks.getAllLive())
        .singleWhere((TaskItem task) => task.title == 'Task overlap');
    expect(recovered.id, isNot('overlap'));
    expect(recovered.color, TaskColor.purple);
    expect(await sync.pendingCount(), 4);
  });

  test(
    'failure rolls back imported rows, outbox and completion marker',
    () async {
      await sync.initializeAccount('account-A');
      final Map<String, dynamic> receipt = _backup(<TaskItem>[
        _task('parent', Granularity.year),
        _task('broken', Granularity.day, parent: 'parent'),
      ]);
      await database.customStatement('''
      CREATE TRIGGER block_import BEFORE INSERT ON tasks
      WHEN NEW.id = 'broken' BEGIN SELECT RAISE(ABORT, 'Test failure'); END
    ''');

      await expectLater(
        actions.importOfflineBackup(receipt),
        throwsA(isA<Exception>()),
      );
      expect(await tasks.getAllLive(), isEmpty);
      expect(await sync.pendingCount(), 0);
      await database.customStatement('DROP TRIGGER block_import');
      expect(await actions.importOfflineBackup(receipt), 2);
      expect((await tasks.getById('broken'))?.parentId, 'parent');
    },
  );

  test('fails safely if saving the offline snapshot fails', () async {
    await sync.initializeAccount('account-A');
    final Map<String, dynamic> receipt = _backup(<TaskItem>[
      _task('copy', Granularity.day),
    ]);
    await expectLater(
      actions.importOfflineBackup(
        receipt,
        beforeImport: () async => throw StateError('Backup failed'),
      ),
      throwsStateError,
    );
    expect(await tasks.getAllLive(), isEmpty);
    expect(await sync.pendingCount(), 0);
    expect(await actions.importOfflineBackup(receipt), 1);
  });

  test('restores text via normal writes and leaves deleted or rejected copies readable', () async {
    await tasks.restoreFromBackupPayload(
      _backup(<TaskItem>[
        _task('live', Granularity.day).copyWith(note: 'Cloud copy'),
        _task('deleted', Granularity.day).copyWith(deletedAtUtcMs: 20),
      ]),
    );
    await sync.initializeAccount('account-A');
    await database.batch((Batch batch) {
      batch.insertAll(database.syncConflicts, <SyncConflictsCompanion>[
        _conflict('restore', 'live', 'note', null),
        _conflict('no-revive', 'deleted', 'title', 'Recoverable text'),
        _conflict('rejected', 'live', 'rejected_task', '{"note":"Long note"}'),
      ]);
    });

    await actions.resolveConflict('restore', restore: true);
    expect((await tasks.getById('live'))?.note, isNull);
    expect(await sync.pendingCount(), 1);
    await expectLater(
      actions.resolveConflict('no-revive', restore: true),
      throwsA(isA<DomainValidationException>()),
    );
    await expectLater(
      actions.resolveConflict('rejected', restore: true),
      throwsA(isA<DomainValidationException>()),
    );
    expect(
      (await actions.conflicts()).map((SyncConflictItem row) => row.id),
      <String>['no-revive', 'rejected'],
    );
    expect(await tasks.getById('deleted'), isNull);
    await actions.resolveConflict('rejected', restore: false);
    expect((await actions.conflicts()).single.id, 'no-revive');
    final SyncConflictRow dismissed = await (database.select(
      database.syncConflicts,
    )..where(($SyncConflictsTable t) => t.id.equals('rejected'))).getSingle();
    expect(dismissed.localValue, '{"note":"Long note"}');
    expect(dismissed.resolvedAt, isNotNull);
  });
}

Map<String, dynamic> _backup(List<TaskItem> tasks) =>
    const BackupValidatorService().serializeBackup(tasks);

TaskItem _task(String id, Granularity granularity, {String? parent}) {
  final String period = switch (granularity) {
    Granularity.year => '2026',
    Granularity.month => '2026-12',
    Granularity.week => '2026-W49',
    Granularity.day => '2026-12-03',
  };
  return TaskItem(
    id: id,
    title: 'Task $id',
    parentId: parent,
    granularity: granularity,
    periodKey: period,
    originalPeriodKey: period,
    deferCount: 0,
    status: TaskStatus.todo,
    sortOrder: 1,
    createdAtUtcMs: 10,
    updatedAtUtcMs: 10,
  );
}

SyncConflictsCompanion _conflict(
  String id,
  String taskId,
  String field,
  String? copy,
) => SyncConflictsCompanion.insert(
  id: id,
  taskId: Value<String>(taskId),
  fieldName: field,
  localValue: Value<String?>(copy),
  createdAt: 123,
);
