import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/http_sync_client.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/repositories/planning_drafts.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';
import 'package:plantree/data/sync/planning_sync.dart';
import 'package:plantree/data/sync/sync_pull_runner.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/plan_batch.dart';
import 'package:plantree/domain/models/planning_edit.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/planning_branch_service.dart';
import 'package:uuid/uuid.dart';

void main() {
  final server = Platform.environment['PLANTREE_TEST_PLANNING_SERVER'];
  _suite(server);
  _suite(
    Platform.environment['PLANTREE_TEST_EDITOR_SERVER'] ?? server,
    editor: true,
  );
}

void _suite(String? url, {bool editor = false}) {
  group(
    editor ? 'editor against isolated Go' : 'planning against isolated Go',
    () {
      const uuid = Uuid();
      late AppDatabase a, b;
      late HttpSyncClient httpA, httpB;
      late PlanningSync left, right;
      late LocalPlanningRepository repoA, repoB;
      late DriftSyncBackend old;
      late _Network network;
      late String uid, first, second;
      setUp(() async {
        final prev = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(() {
          driftRuntimeOptions.dontWarnAboutMultipleDatabases = prev;
        });
        final server = Uri.parse(url!);
        expect(server.host, '127.0.0.1');
        final username = 'p4_${uuid.v4().replaceAll('-', '').substring(0, 16)}';
        final password = 'local-${uuid.v4()}';
        first = uuid.v7();
        second = uuid.v7();
        httpA = HttpSyncClient(serverUri: server, allowInsecureLocal: true);
        httpB = HttpSyncClient(serverUri: server, allowInsecureLocal: true);
        addTearDown(httpA.dispose);
        addTearDown(httpB.dispose);
        uid = (await httpA.register(
          username: username,
          password: password,
          deviceId: first,
          deviceName: 'A',
        )).user.id;
        await httpB.login(
          username: username,
          password: password,
          deviceId: second,
          deviceName: 'B',
        );
        a = AppDatabase(NativeDatabase.memory());
        b = AppDatabase(NativeDatabase.memory());
        addTearDown(a.close);
        addTearDown(b.close);
        old = DriftSyncBackend(a);
        await old.initializeAccount(uid);
        await SyncPullRunner(local: old, remote: httpA).pull();
        network = _Network(httpA.planning);
        left = PlanningSync(a, network, userId: uid, deviceId: first);
        right = PlanningSync(b, httpB.planning, userId: uid, deviceId: second);
        repoA = LocalPlanningRepository(a);
        repoB = LocalPlanningRepository(b);
      });
      Future<void> enable() async {
        await left.upgrade(
          backupConfirmed: true,
          devicesSynced: true,
          backedUpPosition: await old.position(),
        );
        await right.join();
      }

      Future<void> defer(AppDatabase db, String id, String day) async {
        await LocalTaskRepository(db)
            .deferTask(taskId: id, targetPeriodKey: '2026-12-$day');
      }

      const input = CreateTaskInput(
        title: '复核',
        granularity: Granularity.day,
        periodKey: '2026-12-14',
      );
      if (editor) {
        test('workspace edit inverses and order-only updates reach the second device atomically', () async {
          await enable();
          final one = await repoA.createTask(input);
          final two = await repoA.createTask(input);
          final goal = await repoA.saveGoal(title: '目标');
          Future<void> converge() async {
            await left.synchronize();
            await right.synchronize();
            expect(await repoB.exportBackup(), await repoA.exportBackup());
            expect(await left.pendingCount(), 0);
            expect(await right.pendingCount(), 0);
          }

          await converge();
          final order = (await repoA.applyEdit(
            PlanningEdit.sort(await repoA.loadCurrent(), [
              two.id,
            ], OrderMove.first),
          ))!;
          await converge();
          await repoA.reverse((await repoA.reverse(order))!);
          await converge();
          expect((await repoB.load()).events, hasLength(2));
          final moved = (await repoA.applyEdit(
            PlanningEdit.move(await repoA.loadCurrent(), [
              one.id,
              two.id,
            ], TaskParent.goal(goal.id)),
          ))!;
          await converge();
          await repoA.reverse((await repoA.reverse(moved))!);
          await converge();
          final shifted = (await repoA.applyEdit(
            PlanningEdit.period(await repoA.loadCurrent(), {
              one.id: '2026-12-15',
              two.id: '2026-12-15',
            }, defer: true),
          ))!;
          network.lose = true;
          await expectLater(left.synchronize(), throwsA(_code('lost')));
          await converge();
          final undo = (await repoA.reverse(shifted))!;
          await converge();
          await repoA.reverse(undo);
          await converge();
          final title = (await repoA.applyEdit(
            PlanningEdit.rename(await repoA.loadCurrent(), one.id, '更新标题'),
          ))!;
          await repoA.reverse((await repoA.reverse(title))!);
          await converge();
          final data = await repoB.load();
          expect(data.tasks[one.id]!.title, '更新标题');
          expect(data.tasks[two.id]!.goalId, goal.id);
          expect(data.tasks[one.id]!.deferCount, 1);
          expect(data.tasks[two.id]!.deferCount, 1);
          expect(
            data.events.where((e) => e.operationId == shifted.operationId),
            hasLength(2),
          );
        });

        return;
      }
      test(
        'explicit opt in, old clients blocked and offline actions replay once',
        () async {
          await expectLater(
            left.upgrade(
              backupConfirmed: false,
              devicesSynced: true,
              backedUpPosition: await old.position(),
            ),
            throwsA(_code('confirmation_required')),
          );
          await enable();
          await expectLater(
            httpB.pull(null, 0),
            throwsA(_code('sync_protocol_mismatch')),
          );
          final goal = await repoA.saveGoal(title: '论文');
          final t = await repoA.createTask(
            CreateTaskInput(
              title: '实验',
              goalId: goal.id,
              granularity: Granularity.day,
              periodKey: '2026-12-14',
            ),
          );
          await left.synchronize();
          await right.synchronize();
          expect((await repoB.load()).tasks[t.id]!.goalId, goal.id);
          await defer(a, t.id, '15');
          await defer(a, t.id, '16');
          network.lose = true;
          await expectLater(left.synchronize(), throwsA(_code('lost')));
          expect(await left.pendingCount(), 2);
          final restarted = PlanningSync(
            a,
            network,
            userId: uid,
            deviceId: first,
          );
          await restarted.synchronize();
          await right.synchronize();
          final data = await repoB.load();
          expect(data.tasks[t.id]!.deferCount, 2);
          expect(data.events.length, 3);
          expect(data.history.length, 2);
          expect(await repoA.exportBackup(), await repoB.exportBackup());
          expect(await restarted.pendingCount(), 0);
          expect(await right.pendingCount(), 0);
        },
      );
      test('disjoint edits merge and an incompatible later deferral becomes a recoverable draft', () async {
        await enable();
        final t = await repoA.createTask(input);
        await left.synchronize();
        await right.synchronize();
        await repoA.editTask(t, title: '最终复核');
        await defer(b, t.id, '16');
        await left.synchronize();
        await right.synchronize();
        await left.synchronize();
        expect((await repoB.load()).tasks[t.id]!.title, '最终复核');
        await defer(a, t.id, '17');
        await defer(b, t.id, '19');
        await left.synchronize();
        await right.synchronize();
        final data = await repoB.load();
        expect(data.tasks[t.id]!.periodKey, '2026-12-17');
        expect(data.tasks[t.id]!.deferCount, 2);
        expect(data.history.length, 2);
        expect(await repoA.exportBackup(), await repoB.exportBackup());
        final conflict = await b.select(b.syncConflicts).getSingle();
        expect(conflict.fieldName, 'plan_conflict');
        expect(conflict.localValue, contains('2026-12-19'));
        final drafts = PlanningDrafts(b);
        final draft = (await drafts.list()).single;
        expect(draft.items.single.current, contains('2026-12-17'));
        await drafts.resolve(draft, apply: true);
        await drafts.resolve(draft, apply: true);
        await right.synchronize();
        await left.synchronize();
        expect(await drafts.list(), isEmpty);
        final restored = await repoA.load();
        expect(restored.tasks[t.id]!.deferCount, 3);
        expect(restored.tasks[t.id]!.periodKey, '2026-12-19');
        expect(restored.history.length, 3);
        expect(await repoA.exportBackup(), await repoB.exportBackup());
      });
      test('goal actions and undo stay atomic, deletion never resurrects a stale child', () async {
        await enable();
        final g = await repoA.saveGoal(title: '论文');
        final t = await repoA.createTask(input);
        await repoA.reparent(t, TaskParent.goal(g.id));
        await left.synchronize();
        await right.synchronize();
        final plan = PlanBatch(
          impact: const PlanningBranchService().inspect(
            await repoA.load(),
            TaskParent.goal(g.id),
          ),
          action: PlanAction.complete,
          children: {t.id: const ChildDecision.complete()},
        );
        final receipt = await repoA.apply(plan);
        final p = await left.position();
        await left.synchronize();
        expect((await left.position()).sequence, p.sequence + 1);
        await right.synchronize();
        expect((await repoB.load()).tasks[t.id]!.isDone, isTrue);
        await repoA.undo(receipt!);
        await left.synchronize();
        await right.synchronize();
        final data = await repoB.load();
        expect(data.tasks[t.id]!.isTodo, isTrue);
        expect(data.goals[g.id]!.isDone, isFalse);
        await repoA.deleteTask((await repoA.load()).tasks[t.id]!);
        await defer(b, t.id, '19');
        await left.synchronize();
        await right.synchronize();
        expect((await repoB.load()).tasks, isEmpty);
        expect(await repoA.exportBackup(), await repoB.exportBackup());
        expect(await b.select(b.syncConflicts).get(), hasLength(1));
        final drafts = PlanningDrafts(b);
        final deleted = (await drafts.list()).single;
        expect(deleted.canApply, isFalse);
        await expectLater(
          drafts.resolve(deleted, apply: true),
          throwsA(isA<Exception>()),
        );
        await drafts.resolve(deleted, apply: false);
        expect(await drafts.list(), isEmpty);
      });
      test('capability loss, wrong account and corrupt cursors never discard a queue', () async {
        await enable();
        await repoA.createTask(input);
        network.badCapabilities = true;
        await expectLater(
          left.synchronize(),
          throwsA(_code('planning_unavailable')),
        );
        expect(await left.pendingCount(), 1);
        network.badCapabilities = false;
        final wrong = PlanningSync(
          a,
          network,
          userId: 'another-account',
          deviceId: first,
        );
        await expectLater(
          wrong.synchronize(),
          throwsA(_code('account_mismatch')),
        );
        network.badPage = true;
        await expectLater(left.synchronize(), throwsFormatException);
        expect(await left.pendingCount(), 1);
        network.badPage = false;
        await left.synchronize();
        await right.synchronize();
        expect((await repoB.load()).tasks, hasLength(1));
      });
      test('old device may exit between a receipt and its next pull', () async {
        final legacy = DriftSyncBackend(b);
        await legacy.initializeAccount(uid);
        await SyncPullRunner(local: legacy, remote: httpB).pull();
        final t = await LocalTaskRepository(b).createTask(input);
        final q = (await legacy.preparePush(
          (await legacy.position()).epoch!,
          second,
        ))!;
        await legacy.acknowledge(q, await httpB.push(q));
        expect((await legacy.position()).sequence, 0);
        expect(await legacy.pendingCount(), 0);
        await SyncPullRunner(local: old, remote: httpA).pull();
        await enable();
        expect((await repoB.load()).events, isEmpty);
        expect((await repoB.load()).tasks[t.id]!.title, input.title);
        await defer(b, t.id, '20');
        await right.synchronize();
        await left.synchronize();
        expect(await repoA.exportBackup(), await repoB.exportBackup());
        expect((await repoA.load()).history, hasLength(1));
      });
      test('a racing push rebases once, a malformed event rolls back the page and cursor', () async {
        await enable();
        final t = await repoA.createTask(input);
        await left.synchronize();
        await right.synchronize();
        await defer(a, t.id, '17');
        await repoB.editTask((await repoB.load()).tasks[t.id]!, title: '同时更名');
        network.beforePush = () => right.synchronize();
        await left.synchronize();
        await right.synchronize();
        final merged = (await repoA.load()).tasks[t.id]!;
        expect(merged.title, '同时更名');
        expect(merged.periodKey, '2026-12-17');
        expect(merged.deferCount, 1);
        expect(await repoA.exportBackup(), await repoB.exportBackup());
        final cursor = await left.position();
        await defer(b, t.id, '22');
        await right.synchronize();
        network.damageEvent = true;
        await expectLater(left.synchronize(), throwsFormatException);
        expect((await left.position()).sequence, cursor.sequence);
        expect((await repoA.load()).tasks[t.id], merged);
        network.damageEvent = false;
        await left.synchronize();
        expect(await repoA.exportBackup(), await repoB.exportBackup());
      });
      test('stale child rejects the whole completion, and a stale preview cannot override a newer edit', () async {
        await enable();
        final goal = await repoA.saveGoal(title: '论文');
        final t = await repoA.createTask(input);
        await repoA.reparent(t, TaskParent.goal(goal.id));
        await left.synchronize();
        await right.synchronize();
        await repoB.apply(
          PlanBatch(
            impact: const PlanningBranchService().inspect(
              await repoB.load(),
              TaskParent.goal(goal.id),
            ),
            action: PlanAction.complete,
            children: {t.id: const ChildDecision.complete()},
          ),
        );
        await repoA.changeStatus(
          (await repoA.load()).tasks[t.id]!,
          TaskStatus.cancelled,
        );
        await left.synchronize();
        await right.synchronize();
        final data = await repoB.load();
        expect(data.goals[goal.id]!.isDone, isFalse);
        expect(data.tasks[t.id]!.status, TaskStatus.cancelled);
        final drafts = PlanningDrafts(b);
        final stale = (await drafts.list()).single;
        expect(stale.items, hasLength(2));
        await repoA.editTask((await repoA.load()).tasks[t.id]!, title: '重新核对');
        await left.synchronize();
        await right.synchronize();
        await expectLater(
          drafts.resolve(stale, apply: true),
          throwsA(isA<Exception>()),
        );
        final current = (await drafts.list()).single;
        expect(current.version, isNot(stale.version));
        await drafts.resolve(current, apply: true);
        await right.synchronize();
        await left.synchronize();
        final result = await repoA.load();
        expect(result.goals[goal.id]!.isDone, isTrue);
        expect(result.tasks[t.id]!.isDone, isTrue);
        expect(result.tasks[t.id]!.title, '重新核对');
        expect(await repoA.exportBackup(), await repoB.exportBackup());
      });
      test('offline delete detaches unseen children but never unmoves an already reparented child', () async {
        await enable();
        final p = await repoA.createTask(
          const CreateTaskInput(
            title: '上级',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        final g = await repoA.saveGoal(title: '新上级');
        final child = await repoA.createTask(input);
        await repoA.reparent(child, TaskParent.task(p.id));
        await left.synchronize();
        await right.synchronize();
        await repoA.deleteTask((await repoA.load()).tasks[p.id]!);
        await repoB.reparent(
          (await repoB.load()).tasks[child.id]!,
          TaskParent.goal(g.id),
        );
        final unseen = await repoB.createTask(
          CreateTaskInput(
            title: '晚加入',
            parentId: p.id,
            granularity: Granularity.week,
            periodKey: '2026-W51',
          ),
        );
        await right.synchronize();
        await left.synchronize();
        await right.synchronize();
        final result = await repoB.load();
        expect(result.tasks.containsKey(p.id), isFalse);
        expect(result.tasks[child.id]!.goalId, g.id);
        expect(result.tasks[unseen.id]!.parent.isIndependent, isTrue);
        expect(
          result.events.where(
            (e) => e.taskId == unseen.id && e.action == 'reparent',
          ),
          hasLength(1),
        );
        expect(await PlanningDrafts(a).list(), isEmpty);
        expect(await repoA.exportBackup(), await repoB.exportBackup());
      });
      test('a file-backed device resumes offline edits and only resets its local reminder on a new schedule', () async {
        await enable();
        final t = await repoA.createTask(
          const CreateTaskInput(
            title: '排期',
            granularity: Granularity.day,
            periodKey: '2026-12-14',
            startMinute: 600,
            endMinute: 650,
            remindOffsetMinutes: 15,
          ),
        );
        await left.synchronize();
        final dir = await Directory.systemTemp.createTemp('plantree-device-b-');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/device.sqlite');
        final db = AppDatabase(NativeDatabase(file));
        try {
          final active = PlanningSync(
            db,
            httpB.planning,
            userId: uid,
            deviceId: second,
          );
          await active.join();
          final tasks = LocalTaskRepository(db);
          expect(
            await tasks.markNotifiedIfScheduleMatches(
              taskId: t.id,
              expectedPeriodKey: t.periodKey,
              expectedStartMinute: 600,
              expectedRemindOffsetMinutes: 15,
              notifiedAtUtc: DateTime.utc(2026, 12, 14),
            ),
            isTrue,
          );
          expect(await active.pendingCount(), 0);
          expect((await tasks.getById(t.id))!.updatedAtUtcMs, t.updatedAtUtcMs);
          await LocalPlanningRepository(db)
              .editTask((await tasks.getById(t.id))!, title: '断网时改名');
          expect(await active.pendingCount(), 1);
        } finally {
          await db.close();
        }
        final fresh = AppDatabase(NativeDatabase(file));
        addTearDown(fresh.close);
        final client = PlanningSync(
          fresh,
          httpB.planning,
          userId: uid,
          deviceId: second,
        );
        final tasks = LocalTaskRepository(fresh);
        expect(await client.active, isTrue);
        expect(await client.pendingCount(), 1);
        expect((await tasks.getById(t.id))!.title, '断网时改名');
        await client.synchronize();
        await left.synchronize();
        expect((await tasks.getById(t.id))!.notifiedAtUtcMs, isNotNull);
        expect((await repoA.load()).tasks[t.id]!.notifiedAtUtcMs, isNull);
        await defer(a, t.id, '24');
        await left.synchronize();
        await client.synchronize();
        expect((await tasks.getById(t.id))!.notifiedAtUtcMs, isNull);
        expect(await client.pendingCount(), 0);
        expect(
          await LocalPlanningRepository(fresh).exportBackup(),
          await repoA.exportBackup(),
        );
      });
      test('reviewing V2 settings preserves newer unrelated local preferences and local-only switches', () async {
        final legacy = DriftSyncBackend(b);
        await legacy.initializeAccount(uid);
        await SyncPullRunner(local: legacy, remote: httpB).pull();
        final settings = LocalSettingsRepository(b);
        await settings.setDayTimelineEnabled(false);
        await settings.setMobileOverdueExpanded(true);
        await left.upgrade(
          backupConfirmed: true,
          devicesSynced: true,
          backedUpPosition: await old.position(),
        );
        await right.join(reviewLegacy: true);
        final drafts = PlanningDrafts(b);
        final stale = (await drafts.list()).single;
        expect(stale.items.single.proposed, contains('时间轴关闭'));
        await settings.setViewEnabled(Granularity.year, false);
        await expectLater(
          drafts.resolve(stale, apply: true),
          throwsA(isA<Exception>()),
        );
        await drafts.resolve((await drafts.list()).single, apply: true);
        expect((await settings.getSettings()).yearViewEnabled, isFalse);
        await right.synchronize();
        await left.synchronize();
        expect(await right.pendingCount(), 0);
        final remote = await LocalSettingsRepository(a).getSettings();
        expect(remote.yearViewEnabled, isFalse);
        expect(remote.dayTimelineEnabled, isFalse);
        expect(remote.mobileOverdueExpanded, isFalse);
        expect((await settings.getSettings()).mobileOverdueExpanded, isTrue);
      });
      test('legacy queue and uncertain request require explicit review, then restore in order', () async {
        final legacy = DriftSyncBackend(b);
        await legacy.initializeAccount(uid);
        await SyncPullRunner(local: legacy, remote: httpB).pull();
        final task = await LocalTaskRepository(b).createTask(input);
        final pending = await legacy.preparePush(
          (await legacy.position()).epoch!,
          second,
        );
        expect(pending, isNotNull);
        await LocalTaskRepository(b)
            .updateTask(UpdateTaskInput(taskId: task.id, title: '旧端积压'));
        await defer(b, task.id, '16');
        await defer(b, task.id, '17');
        await left.upgrade(
          backupConfirmed: true,
          devicesSynced: true,
          backedUpPosition: await old.position(),
        );
        await expectLater(right.join(), throwsA(_code('legacy_pending')));
        expect(await legacy.pendingCount(), 4);
        expect(
          await legacy.preparePush((await legacy.position()).epoch!, second),
          pending,
        );
        await right.join(reviewLegacy: true);
        final drafts = PlanningDrafts(b);
        final initial = await drafts.list();
        expect(initial, hasLength(4));
        expect(initial.first.canApply, isTrue);
        expect(initial.last.canApply, isFalse);
        expect((await repoB.load()).history, isEmpty);
        for (var count = 4; count > 0; count--) {
          final queued = await drafts.list();
          expect(queued, hasLength(count));
          await drafts.resolve(queued.first, apply: true);
        }
        await right.synchronize();
        await left.synchronize();
        final data = await repoA.load();
        expect(data.tasks[task.id]!.title, '旧端积压');
        expect(data.tasks[task.id]!.deferCount, 2);
        expect(data.tasks[task.id]!.periodKey, '2026-12-17');
        expect(data.history, hasLength(2));
        expect(data.events.where((e) => e.action == 'defer'), hasLength(2));
        expect(await repoA.exportBackup(), await repoB.exportBackup());
      });
      test('restore requires confirmation, recovers pending changes, and deduplicates accepted events', () async {
        await enable();
        final t = await repoA.createTask(input);
        await left.synchronize();
        await defer(a, t.id, '16');
        network.lose = true;
        await expectLater(left.synchronize(), throwsA(_code('lost')));
        network.replay = null;
        await defer(a, t.id, '17');
        await a.customStatement(
          "UPDATE sync_meta SET value='expired' WHERE key='sync_epoch'",
        );
        await expectLater(
          left.synchronize(),
          throwsA(_code('sync_reset_required')),
        );
        expect(await left.pendingCount(), 2);
        await left.synchronize(confirmRestore: true);
        await right.synchronize();
        expect((await repoB.load()).tasks[t.id]!.deferCount, 2);
        expect(await left.pendingCount(), 0);
        expect(await PlanningDrafts(a).list(), isEmpty);
        expect(await repoA.exportBackup(), await repoB.exportBackup());
      });
      test(
        'upgrade is blocked with a pending or an in-flight v2 request',
        () async {
          final t = await LocalTaskRepository(a).createTask(input);
          final p = await old.position();
          await expectLater(
            left.upgrade(
              backupConfirmed: true,
              devicesSynced: true,
              backedUpPosition: p,
            ),
            throwsA(_code('legacy_pending')),
          );
          final pending = (await old.preparePush(p.epoch!, first))!;
          await expectLater(
            left.upgrade(
              backupConfirmed: true,
              devicesSynced: true,
              backedUpPosition: p,
            ),
            throwsA(_code('legacy_pending')),
          );
          await old.acknowledge(pending, await httpA.push(pending));
          await SyncPullRunner(local: old, remote: httpA).pull();
          await expectLater(
            left.upgrade(
              backupConfirmed: true,
              devicesSynced: true,
              backedUpPosition: p,
            ),
            throwsA(_code('sync_cursor_changed')),
          );
          await enable();
          expect((await repoB.load()).events, isEmpty);
          await defer(b, t.id, '17');
          await right.synchronize();
          await left.synchronize();
          expect((await repoA.load()).history, hasLength(1));
        },
      );
    },
    skip: url == null
        ? 'Use scripts/test_planning_sync.ps1 with a disposable server'
        : false,
  );
}

Matcher _code(String code) =>
    isA<SyncRemoteException>().having((e) => e.code, 'code', code);

class _Network implements PlanningRemote {
  _Network(this.source);
  final PlanningRemote source;
  bool lose = false, badCapabilities = false, badPage = false;
  String? replay;
  bool damageEvent = false;
  Future<void> Function()? beforePush;
  @override
  Future<SyncJson> status() async => {
    ...await source.status(),
    if (badCapabilities) 'plan_history': false,
  };
  @override
  Future<SyncJson> upgrade(SyncJson confirmation) =>
      source.upgrade(confirmation);
  @override
  Future<SyncJson> push(SyncJson request) async {
    if (replay != null) {
      expect(jsonEncode(request), replay);
      replay = null;
    }
    final hook = beforePush;
    beforePush = null;
    await hook?.call();
    final result = await source.push(request);
    if (lose) {
      lose = false;
      replay = jsonEncode(request);
      throw const SyncRemoteException('lost');
    }
    return result;
  }

  @override
  Future<SyncJson> pull(String? epoch, int since, {int limit = 100}) async {
    final body = await source.pull(epoch, since, limit: 1);
    if (damageEvent) {
      final changes = (body['commits']! as List<Object?>).single! as SyncJson;
      final e = (changes['plan_events']! as List<Object?>).single! as SyncJson;
      e['after_schedule'] = {'start_minute': 30, 'end_minute': 60};
    }
    return {...body, if (badPage) 'next_seq': -1};
  }

  @override
  Stream<int> subscribe() => source.subscribe();
  @override
  void dispose() => source.dispose();
}
