import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/http_sync_client.dart';
import 'package:plantree/core/platform/planning_lab_host.dart';
import 'package:plantree/data/sync/local_planning_lab.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/plan_batch.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/repositories/planning_lab.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/services/planning_branch_service.dart';
import 'package:uuid/uuid.dart';

void main() {
  final root = Platform.environment['PLANTREE_TEST_LAB_ROOT'];
  test(
    'the Windows launcher restores a fresh copy, revokes old sessions and preserves the pending device',
    () async {
      final dir = Directory(root!);
      expect(Platform.isWindows, isTrue);
      expect(
        dir.parent.uri.pathSegments.where((s) => s.isNotEmpty).last,
        matches(RegExp(r'^p4-tests-[a-f0-9]{32}$')),
      );
      final prev = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(() {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = prev;
      });
      final port = int.parse(await File('$root/test.port').readAsString());
      final password = Platform.environment['PLANTREE_TEST_LAB_PASSWORD']!;
      Future<PlanningLabHost> host(String label) => PlanningLabHost.forDevice(
        root: dir,
        label: label,
        port: port,
        password: password,
      );
      final first = await host('A');
      final second = await host('B');
      final a = LocalPlanningLab(first);
      final b = LocalPlanningLab(second);
      addTearDown(a.close);
      addTearDown(b.close);
      expect(first.deviceId, isNot(second.deviceId));
      expect(first.database.path, isNot(second.database.path));
      expect(await b.connect(), LabStage.waiting);
      expect(await a.connect(), LabStage.upgrade);
      expect(await a.hasLocalWorkspace, isFalse);
      final originalBackup = await first.backup.readAsString();
      final backup = jsonDecode(originalBackup) as Map<String, dynamic>;
      expect(backup['tasks'], hasLength(1));
      await a.enable();
      expect(await b.connect(), LabStage.workspace);
      final task = (await b.load()).tasks.values.single;
      expect(task.title, '复核实验数据');
      expect((await b.load()).events, isEmpty);
      final active = File('$root/active-server.txt');
      final originalServer = await active.readAsString();
      final probe = HttpSyncClient(
        serverUri: first.server,
        allowInsecureLocal: true,
      );
      addTearDown(probe.dispose);
      Future<void> login() async {
        await probe.login(
          username: 'planning_lab',
          password: password,
          deviceId: const Uuid().v7(),
          deviceName: 'Restore session check',
        );
      }

      await login();
      final before = await probe.planning.status();
      expect(before['protocol_version'], 2);
      final today = DateTime.parse(task.periodKey);
      String period(int day) => Granularity.day.periodKeyForDate(
        DateTime(today.year, today.month, today.day + day),
      );
      Future<void> postpone(LocalPlanningLab device, int day) async {
        final plan = PlanBatch(
          impact: const PlanningBranchService().inspect(
            await device.load(),
            TaskParent.task(task.id),
          ),
          action: PlanAction.defer,
          period: period(day),
        );
        await device.repository.apply(plan);
      }

      await postpone(b, 2);
      await postpone(a, 1);
      expect(await a.connect(), LabStage.workspace);
      expect(await b.connect(), LabStage.workspace);
      final draft = (await b.drafts()).single;
      expect(draft.items.single.proposed, contains(period(2)));
      expect((await b.load()).tasks[task.id]!.deferCount, 1);
      await b.resolve(draft, true, const []);
      expect(await b.pending(), 1);
      await a.simulateRestore();
      expect(await active.readAsString(), isNot(originalServer));
      expect(
        await File('$root/$originalServer/plantree.sqlite').exists(),
        isTrue,
      );
      await expectLater(
        probe.planning.status(),
        throwsA(
          isA<SyncRemoteException>().having((e) => e.status, 'status', 401),
        ),
      );
      await login();
      final restored = await probe.planning.status();
      expect(restored['epoch'], isNot(before['epoch']));
      expect(restored['protocol_version'], 2);
      expect(await a.connect(), LabStage.restore);
      expect(await b.connect(), LabStage.restore);
      expect(await b.pending(), 1);
      expect(await a.connect(confirmedRestore: true), LabStage.workspace);
      expect((await a.load()).tasks[task.id]!.periodKey, period(1));
      expect(await b.connect(confirmedRestore: true), LabStage.workspace);
      expect(await b.pending(), 0);
      expect(await a.connect(), LabStage.workspace);
      expect(
        await a.repository.exportBackup(),
        await b.repository.exportBackup(),
      );
      final finalData = await a.load();
      expect(finalData.tasks[task.id]!.periodKey, period(2));
      expect(finalData.tasks[task.id]!.deferCount, 2);
      expect(finalData.history, hasLength(2));
      expect(await first.backup.readAsString(), originalBackup);
      expect((await host('A')).deviceId, first.deviceId);
      expect(await b.drafts(), isEmpty);
    },
    skip: root == null
        ? 'Run scripts/test_planning_sync.ps1 with a disposable local lab'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
