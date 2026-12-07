import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/http_sync_client.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/cloud_sync_engine.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:uuid/uuid.dart';

void main() {
  final String? testServer = Platform.environment['PLANTREE_TEST_SERVER'];

  test(
    'two SQLite clients converge against Go after an uncertain Push',
    () async {
      final bool previousWarning =
          driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(() {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousWarning;
      });
      final Uri server = Uri.parse(testServer!);
      const Uuid uuid = Uuid();
      final String username =
          'it_${uuid.v4().replaceAll('-', '').substring(0, 20)}';
      final String password = 'integration-test-${uuid.v4()}';
      final String firstId = uuid.v7();
      final String secondId = uuid.v7();
      final HttpSyncClient firstHttp = HttpSyncClient(
        serverUri: server,
        allowInsecureLocal: true,
      );
      final HttpSyncClient secondHttp = HttpSyncClient(
        serverUri: server,
        allowInsecureLocal: true,
      );
      addTearDown(firstHttp.dispose);
      addTearDown(secondHttp.dispose);
      expect((await firstHttp.health()).taskColorsSupported, isTrue);
      final SyncSession session = await firstHttp.register(
        username: username,
        password: password,
        deviceId: firstId,
        deviceName: 'Dart A',
      );
      await secondHttp.login(
        username: username,
        password: password,
        deviceId: secondId,
        deviceName: 'Dart B',
      );

      final AppDatabase dbA = AppDatabase(NativeDatabase.memory());
      final AppDatabase dbB = AppDatabase(NativeDatabase.memory());
      addTearDown(dbA.close);
      addTearDown(dbB.close);
      final DriftSyncBackend localA = DriftSyncBackend(dbA);
      final DriftSyncBackend localB = DriftSyncBackend(dbB);
      await localA.initializeAccount(session.user.id);
      await localB.initializeAccount(session.user.id);
      final LocalTaskRepository tasksA = LocalTaskRepository(dbA);
      final LocalTaskRepository tasksB = LocalTaskRepository(dbB);
      final CloudSyncEngine engineA = CloudSyncEngine(
        local: localA,
        remote: _DropFirstReceipt(firstHttp),
        deviceId: firstId,
      );
      final CloudSyncEngine engineB = CloudSyncEngine(
        local: localB,
        remote: secondHttp,
        deviceId: secondId,
      );
      addTearDown(engineA.close);
      addTearDown(engineB.close);

      final TaskItem parent = await tasksA.createTask(
        const CreateTaskInput(
          title: 'Parent plan',
          granularity: Granularity.year,
          periodKey: '2026',
        ),
      );
      final TaskItem child = await tasksA.createTask(
        CreateTaskInput(
          title: 'Child plan',
          granularity: Granularity.day,
          periodKey: '2026-12-02',
          parentId: parent.id,
          color: TaskColor.blue,
        ),
      );
      await engineA.synchronize();
      expect(await localA.pendingCount(), 2);
      await tasksA.updateTask(
        UpdateTaskInput(
          taskId: child.id,
          title: 'Edited while acknowledgement was missing',
        ),
      );
      await engineA.synchronize();
      await engineB.synchronize();
      expect(
        await localA.pendingCount(),
        0,
        reason: engineA.currentStatus.error,
      );
      final TaskItem? remotelyCreated = await tasksB.getById(child.id);
      expect(
        remotelyCreated?.title,
        'Edited while acknowledgement was missing',
        reason: engineB.currentStatus.error,
      );
      expect(remotelyCreated?.parentId, parent.id);
      expect(remotelyCreated?.color, TaskColor.blue);

      await tasksA.updateTask(
        UpdateTaskInput(taskId: child.id, title: 'Edited on A'),
      );
      await tasksB.updateTask(
        UpdateTaskInput(
          taskId: child.id,
          note: 'Edited on B',
          color: TaskColor.orange,
        ),
      );
      await engineA.synchronize();
      await engineB.synchronize();
      await engineA.synchronize();
      for (final LocalTaskRepository tasks in <LocalTaskRepository>[
        tasksA,
        tasksB,
      ]) {
        final TaskItem? merged = await tasks.getById(child.id);
        expect(merged?.title, 'Edited on A');
        expect(merged?.note, 'Edited on B');
        expect(merged?.color, TaskColor.orange);
      }

      await tasksA.updateTask(UpdateTaskInput(taskId: child.id, color: null));
      await engineA.synchronize();
      await engineB.synchronize();
      expect((await tasksB.getById(child.id))?.color, isNull);
      expect(
        await localA.pendingCount(),
        0,
        reason: engineA.currentStatus.error,
      );

      await tasksA.updateTask(
        UpdateTaskInput(taskId: child.id, note: 'Note A'),
      );
      await tasksB.updateTask(
        UpdateTaskInput(taskId: child.id, note: 'Note B'),
      );
      await engineA.synchronize();
      await engineB.synchronize();
      await engineA.synchronize();
      final String? agreed = (await tasksA.getById(child.id))?.note;
      expect(agreed, isIn(<String>['Note A', 'Note B']));
      expect((await tasksB.getById(child.id))?.note, agreed);
      for (final AppDatabase database in <AppDatabase>[dbA, dbB]) {
        final SyncConflictRow saved = await database
            .select(database.syncConflicts)
            .getSingle();
        expect(saved.taskId, child.id);
        expect(saved.fieldName, 'note');
        expect(saved.remoteValue, agreed);
        expect(saved.localValue, agreed == 'Note A' ? 'Note B' : 'Note A');
      }

      await tasksA.softDeleteTask(parent.id);
      await engineA.synchronize();
      await engineB.synchronize();
      expect(await tasksB.getById(parent.id), isNull);
      expect((await tasksB.getById(child.id))?.parentId, isNull);
    },
    skip: testServer == null
        ? 'Start the disposable Go integration server and set PLANTREE_TEST_SERVER.'
        : false,
  );
}

class _DropFirstReceipt implements SyncRemote {
  _DropFirstReceipt(this._client);

  final HttpSyncClient _client;
  bool _drop = true;

  @override
  Stream<int> subscribe() => _client.subscribe();

  @override
  Future<SyncJson> pull(String? epoch, int since, {int limit = 100}) =>
      _client.pull(epoch, since, limit: limit);

  @override
  Future<SyncJson> push(SyncJson request) async {
    final SyncJson response = await _client.push(request);
    if (_drop) {
      _drop = false;
      throw const SyncRemoteException(
        'network_error',
        'test drops committed receipt',
      );
    }
    return response;
  }

  @override
  void dispose() => _client.dispose();
}
