import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

const String _device = 'desktop';
const String _epoch = 'server-1';

void main() {
  test(
    'legacy server can accept an ordinary task without the color key',
    () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final DriftSyncBackend backend = await _account(db);
      await LocalTaskRepository(db).createTask(_newTask('No color'));

      final SyncJson request = (await backend.preparePush(
        _epoch,
        _device,
        taskColorsSupported: false,
      ))!;
      expect(_singleMutation(request).containsKey('color_key'), isFalse);
      await backend.acknowledge(request, _receipt(request, 1));
      expect(await backend.pendingCount(), 0);
    },
  );

  test(
    'legacy pull cannot erase a color or discard an outstanding clear',
    () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final DriftSyncBackend backend = await _account(db);
      final LocalTaskRepository tasks = LocalTaskRepository(db);
      final SyncJson serverTask = _remoteTask('colored-task', 1);
      await backend.applyPull(<String, Object?>{
        ..._page(<SyncJson>[
          _commit(1, <SyncJson>[
            <String, Object?>{...serverTask, 'color_key': 'blue'},
          ]),
        ]),
        'task_colors': true,
      });
      final SyncJson legacy = _page(<SyncJson>[
        _commit(2, <SyncJson>[
          <String, Object?>{...serverTask, 'server_version': 2},
        ]),
      ]);
      final Matcher upgradeRequired = throwsA(
        isA<SyncRemoteException>().having(
          (error) => error.code,
          'code',
          taskColorsUpgradeRequiredCode,
        ),
      );
      await expectLater(backend.applyPull(legacy), upgradeRequired);
      expect((await tasks.getById('colored-task'))!.color, TaskColor.blue);
      expect((await backend.position()).sequence, 1);

      await tasks.updateTask(
        const UpdateTaskInput(taskId: 'colored-task', color: null),
      );
      final SyncJson pending = (await backend.preparePush(_epoch, _device))!;
      expect(_singleMutation(pending)['fields'], <String>['color_key']);
      expect(_singleMutation(pending).containsKey('color_key'), isFalse);
      await expectLater(
        backend.preparePush(_epoch, _device, taskColorsSupported: false),
        upgradeRequired,
      );
      await expectLater(
        backend.replaceBaseline(
          'restored',
          <SyncJson>[],
          0,
          taskColorsSupported: false,
        ),
        upgradeRequired,
      );
      expect(await backend.pendingCount(), 1);
      expect((await backend.position()).epoch, _epoch);
      expect(await backend.preparePush(_epoch, _device), pending);
      await backend.acknowledge(pending, _receipt(pending, 2));
      expect(await backend.pendingCount(), 0);
      expect((await tasks.getById('colored-task'))!.color, isNull);
    },
  );

  test(
    'persisted batch survives restart and ACK preserves a newer edit',
    () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'pt_outbox_',
      );
      addTearDown(() => directory.delete(recursive: true));
      final File file = File(
        '${directory.path}${Platform.pathSeparator}account.sqlite',
      );
      final AppDatabase firstDb = AppDatabase(NativeDatabase(file));
      late final String id;
      late final SyncJson original;
      try {
        final DriftSyncBackend backend = await _account(firstDb);
        final LocalTaskRepository tasks = LocalTaskRepository(firstDb);
        id = (await tasks.createTask(_newTask('Original'))).id;
        original = (await backend.preparePush(_epoch, _device))!;
        await tasks.updateTask(
          UpdateTaskInput(taskId: id, title: 'Edited while sending'),
        );
      } finally {
        await firstDb.close();
      }

      final AppDatabase db = AppDatabase(NativeDatabase(file));
      addTearDown(db.close);
      final DriftSyncBackend restarted = DriftSyncBackend(db);
      await restarted.initializeAccount('user');
      await expectLater(restarted.initializeAccount('other'), throwsStateError);
      expect(await restarted.preparePush(_epoch, _device), original);
      expect(await restarted.pendingCount(), 2);
      final SyncJson receipt = _receipt(original, 1);
      await expectLater(
        restarted.acknowledge(<String, Object?>{
          ...original,
          'device_id': 'wrong',
        }, receipt),
        throwsFormatException,
      );
      await restarted.acknowledge(original, receipt);
      expect((await restarted.position()).sequence, 0);
      expect(await restarted.pendingCount(), 1);
      expect((await _row(db, id)).title, 'Edited while sending');
      expect((await _row(db, id)).syncDirty, 1);
      final SyncJson next = (await restarted.preparePush(_epoch, _device))!;
      expect(next['batch_id'], isNot(original['batch_id']));
      expect(_singleMutation(next)['base_version'], 1);
      expect(_singleMutation(next)['fields'], <String>['title']);
    },
  );

  test(
    'pull retains local edits and resets reminder only when schedule changes',
    () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final DriftSyncBackend backend = await _account(db);
      final LocalTaskRepository tasks = LocalTaskRepository(db);
      final SyncJson parent = _remoteTask('parent', 4);
      final SyncJson child = <String, Object?>{
        ..._remoteTask('child', 1),
        'parent_id': 'parent',
        'start_minute': 540,
        'end_minute': 600,
        'remind_offset_minutes': 15,
      };
      await backend.applyPull(
        _page(<SyncJson>[
          _commit(1, <SyncJson>[child, parent]),
        ]),
      );
      expect((await _row(db, 'child')).parentId, 'parent');
      final DateTime stamp = DateTime.utc(2026, 12, 2, 8, 30);
      expect(
        await tasks.markNotifiedIfScheduleMatches(
          taskId: 'child',
          expectedPeriodKey: '2026-12-02',
          expectedStartMinute: 540,
          expectedRemindOffsetMinutes: 15,
          notifiedAtUtc: stamp,
        ),
        isTrue,
      );
      await tasks.updateTask(
        const UpdateTaskInput(taskId: 'child', note: 'Local note'),
      );

      final SyncJson remoteTitle = <String, Object?>{
        ...child,
        'title': 'Remote title',
        'server_version': 2,
      };
      final SyncJson conflict = <String, Object?>{
        'id': 'conflict-1',
        'task_id': 'child',
        'field_name': 'title',
        'losing_value': 'Losing title',
        'winning_value': 'Remote title',
        'created_at': 2,
      };
      await backend.applyPull(
        _page(<SyncJson>[
          <String, Object?>{
            ..._commit(2, <SyncJson>[remoteTitle]),
            'conflicts': <SyncJson>[conflict],
          },
        ]),
      );
      final TaskRow beforeMove = await _row(db, 'child');
      expect(beforeMove.title, 'Remote title');
      expect(beforeMove.note, 'Local note');
      expect(beforeMove.notifiedAt, stamp.millisecondsSinceEpoch);
      expect(
        await db.select(db.syncConflicts).getSingle(),
        isA<SyncConflictRow>(),
      );

      final SyncJson moved = <String, Object?>{
        ...remoteTitle,
        'parent_id': null,
        'period_key': '2026-12-03',
        'server_version': 3,
      };
      await backend.applyPull(
        _page(<SyncJson>[
          _commit(3, <SyncJson>[
            moved,
            <String, Object?>{...parent, 'server_version': 2, 'deleted_at': 12},
          ]),
        ]),
      );
      final TaskRow afterMove = await _row(db, 'child');
      expect(afterMove.parentId, isNull);
      expect(afterMove.notifiedAt, isNull);
      expect(afterMove.note, 'Local note');
      expect((await backend.position()).sequence, 3);
      expect(await backend.pendingCount(), 1);
    },
  );

  test(
    'restores a reference deferred until the parent arrives from Pull',
    () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final DriftSyncBackend backend = await _account(db);
      final SyncJson child = _remoteTask('child', 1);
      await backend.applyPull(
        _page(<SyncJson>[
          _commit(1, <SyncJson>[child]),
        ]),
      );
      await LocalTaskRepository(
        db,
      ).updateTask(const UpdateTaskInput(taskId: 'child', title: 'Title edit'));
      final SyncJson request = (await backend.preparePush(_epoch, _device))!;
      final SyncJson receipt = _receipt(
        request,
        3,
        overrides: <String, Object?>{'parent_id': 'new-parent'},
      );
      await backend.acknowledge(request, receipt);
      expect((await _row(db, 'child')).parentId, isNull);

      await backend.applyPull(
        _page(<SyncJson>[
          _commit(2, <SyncJson>[_remoteTask('new-parent', 4)]),
        ]),
      );
      expect((await _row(db, 'child')).parentId, 'new-parent');
    },
  );

  test('an epoch reset preserves local edits and remints the batch', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final DriftSyncBackend backend = await _account(db);
    final SyncJson previous = _remoteTask('child', 1);
    await backend.applyPull(
      _page(<SyncJson>[
        _commit(1, <SyncJson>[previous]),
      ]),
    );
    await LocalTaskRepository(
      db,
    ).updateTask(const UpdateTaskInput(taskId: 'child', title: 'Unsent title'));
    final SyncJson oldRequest = (await backend.preparePush(_epoch, _device))!;
    const String restored = 'server-2';
    await backend.replaceBaseline(restored, <SyncJson>[], 0);

    expect((await _row(db, 'child')).title, 'Unsent title');
    expect((await backend.position()).epoch, restored);
    expect(await backend.pendingCount(), 1);
    await backend.acknowledge(oldRequest, _receipt(oldRequest, 2));
    expect(await backend.pendingCount(), 1);
    final SyncJson newRequest = (await backend.preparePush(restored, _device))!;
    expect(newRequest['batch_id'], isNot(oldRequest['batch_id']));
    expect(newRequest['epoch'], restored);
    expect(_singleMutation(newRequest)['base_version'], 0);
    expect(_singleMutation(newRequest).containsKey('fields'), isFalse);
  });

  test(
    'batch rejection isolates a bad record and retains a recoverable copy',
    () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final DriftSyncBackend backend = await _account(db);
      final LocalTaskRepository tasks = LocalTaskRepository(db);
      final TaskItem first = await tasks.createTask(_newTask('First'));
      final TaskItem second = await tasks.createTask(_newTask('Second'));
      final SyncJson batch = (await backend.preparePush(_epoch, _device))!;
      expect(batch['tasks'], hasLength(2));
      await backend.rejectPush(batch, 'Invalid batch');
      expect(await backend.pendingCount(), 2);
      final SyncJson solo = (await backend.preparePush(_epoch, _device))!;
      expect(_singleMutation(solo)['id'], first.id);
      await backend.rejectPush(solo, 'Rejected by server');
      expect(await backend.pendingCount(), 1);
      final SyncConflictRow copy = await db
          .select(db.syncConflicts)
          .getSingle();
      expect(copy.taskId, first.id);
      expect(copy.fieldName, 'rejected_task');
      expect(jsonDecode(copy.localValue!), containsPair('title', 'First'));
      expect(copy.remoteValue, 'Rejected by server');
      final SyncJson survivor = (await backend.preparePush(_epoch, _device))!;
      expect(_singleMutation(survivor)['id'], second.id);
    },
  );

  test('initial preference mutation goes out as a complete snapshot', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final DriftSyncBackend backend = await _account(db);
    final LocalSettingsRepository settings = LocalSettingsRepository(db);
    await settings.setDayTimelineEnabled(false);
    final SyncJson request = (await backend.preparePush(_epoch, _device))!;
    expect(request['tasks'], isEmpty);
    final SyncJson mutation = request['preferences']! as SyncJson;
    expect(mutation['base_version'], 0);
    expect(mutation.containsKey('fields'), isFalse);
    expect(mutation['prefs'], containsPair('day_timeline_enabled', false));
    expect(mutation['prefs'], containsPair('day_view_enabled', true));
  });
}

Future<DriftSyncBackend> _account(AppDatabase db) async {
  final DriftSyncBackend backend = DriftSyncBackend(db);
  await backend.initializeAccount('user');
  await backend.applyPull(_page(<SyncJson>[]));
  return backend;
}

CreateTaskInput _newTask(String title) => CreateTaskInput(
  title: title,
  granularity: Granularity.day,
  periodKey: '2026-12-02',
);

Future<TaskRow> _row(AppDatabase db, String id) => (db.select(
  db.tasks,
)..where(($TasksTable task) => task.id.equals(id))).getSingle();

SyncJson _remoteTask(String id, int granularity) => <String, Object?>{
  'id': id,
  'title': 'Previous title',
  'note': null,
  'parent_id': null,
  'granularity': granularity,
  'period_key': granularity == 4 ? '2026' : '2026-12-02',
  'original_period_key': granularity == 4 ? '2026' : '2026-12-02',
  'defer_count': 0,
  'start_minute': null,
  'end_minute': null,
  'remind_offset_minutes': null,
  'status': 0,
  'sort_order': 1000.0,
  'created_at': 1000,
  'updated_at': 1000,
  'completed_at': null,
  'deleted_at': null,
  'server_version': 1,
  'server_seq': 1,
  'last_modified_by': 'other-device',
};

SyncJson _page(List<SyncJson> commits) => <String, Object?>{
  'epoch': _epoch,
  'next_seq': commits.isEmpty ? 0 : commits.last['seq'],
  'has_more': false,
  'commits': commits,
};

SyncJson _commit(int seq, List<SyncJson> rows) => <String, Object?>{
  'seq': seq,
  'tasks': rows,
};

SyncJson _singleMutation(SyncJson request) =>
    (request['tasks']! as List<SyncJson>).single;

SyncJson _receipt(SyncJson request, int version, {SyncJson? overrides}) =>
    <String, Object?>{
      'epoch': request['epoch'],
      'latest_seq': version,
      'tasks': <SyncJson>[
        <String, Object?>{
          ..._singleMutation(request),
          'server_version': version,
          'server_seq': version,
          'last_modified_by': _device,
          'resolution': 'accepted',
          ...?overrides,
        },
      ],
    };
