import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/notification_service.dart';
import 'package:plantree/core/platform/reminder_polling_runner.dart';
import 'package:plantree/core/platform/startup_launch_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/reminder_evaluation_service.dart';

class _FakeNotificationService implements NotificationService {
  bool shouldSucceed = true;
  bool shouldThrow = false;
  Future<void> Function(DueReminderItem item)? onBeforeReturn;
  final List<DueReminderItem> delivered = <DueReminderItem>[];

  @override
  bool get isInitialized => true;

  @override
  Future<bool> initialize({void Function()? onNotificationClicked}) async =>
      true;

  @override
  Future<bool> showReminder(DueReminderItem reminder) async {
    if (onBeforeReturn != null) {
      await onBeforeReturn!(reminder);
    }
    if (shouldThrow) {
      throw StateError('Simulated WinToast failure');
    }
    if (!shouldSucceed) {
      return false;
    }
    delivered.add(reminder);
    return true;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase db;
  late LocalTaskRepository repo;
  late DateTime currentUtc;

  setUp(() {
    currentUtc = DateTime.utc(2026, 11, 30, 1, 0, 0);
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    repo = LocalTaskRepository(db, clockUtc: () => currentUtc);
  });

  tearDown(() async {
    await db.close();
  });

  test('delivers cross-midnight reminder, deduplicates on restart, and preserves updated_at',
      () async {
    final TaskItem task = await repo.createTask(
      const CreateTaskInput(
        title: '次日零点发布',
        granularity: Granularity.day,
        periodKey: '2026-12-01',
        startMinute: 10,
        endMinute: 40,
        remindOffsetMinutes: 30,
      ),
    );
    final int originalUpdatedAt = task.updatedAtUtcMs;

    final DateTime fakeLocalNow = DateTime(2026, 11, 30, 23, 45);
    currentUtc = DateTime.utc(2026, 11, 30, 15, 45);

    final _FakeNotificationService notifier1 = _FakeNotificationService();
    final ReminderPollingRunner runner1 = ReminderPollingRunner(
      taskRepository: repo,
      notificationService: notifier1,
      localClock: () => fakeLocalNow,
      utcClock: () => currentUtc,
    );
    await runner1.start();
    await runner1.dispose();

    expect(notifier1.delivered, hasLength(1));
    expect(notifier1.delivered.single.task.id, task.id);

    final TaskItem persisted = (await repo.getById(task.id))!;
    expect(persisted.notifiedAtUtcMs, currentUtc.millisecondsSinceEpoch);
    expect(persisted.updatedAtUtcMs, originalUpdatedAt);

    // Simulated cold restart -> must NOT notify again
    final _FakeNotificationService notifier2 = _FakeNotificationService();
    final ReminderPollingRunner runner2 = ReminderPollingRunner(
      taskRepository: repo,
      notificationService: notifier2,
      localClock: () => DateTime(2026, 11, 30, 23, 50),
      utcClock: () => DateTime.utc(2026, 11, 30, 15, 50),
    );
    await runner2.start();
    await runner2.dispose();
    expect(notifier2.delivered, isEmpty);
  });

  test('serializes concurrent scan calls so each task notifies only once',
      () async {
    await repo.createTask(
      const CreateTaskInput(
        title: '防重入并发扫描测试',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 600,
        endMinute: 660,
        remindOffsetMinutes: 10,
      ),
    );

    final Completer<void> gate = Completer<void>();
    final _FakeNotificationService notifier = _FakeNotificationService()
      ..onBeforeReturn = (_) => gate.future;
    final ReminderPollingRunner runner = ReminderPollingRunner(
      taskRepository: repo,
      notificationService: notifier,
      localClock: () => DateTime(2026, 11, 30, 9, 55),
      utcClock: () => currentUtc,
    );

    final Future<void> firstScan = runner.scanNow();
    final Future<void> secondScan = runner.triggerResumeScan();
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    await Future.wait(<Future<void>>[firstScan, secondScan]);
    await runner.dispose();

    expect(notifier.delivered, hasLength(1));
  });

  test('retries after notification failure and re-notifies after rescheduling',
      () async {
    final TaskItem task = await repo.createTask(
      const CreateTaskInput(
        title: '可重试并改期提醒',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 600,
        endMinute: 660,
        remindOffsetMinutes: 10,
      ),
    );

    final _FakeNotificationService notifier = _FakeNotificationService()
      ..shouldSucceed = false;
    DateTime localNow = DateTime(2026, 11, 30, 9, 55);

    final ReminderPollingRunner runner = ReminderPollingRunner(
      taskRepository: repo,
      notificationService: notifier,
      localClock: () => localNow,
      utcClock: () => currentUtc,
    );

    // First attempt fails -> notified_at remains NULL
    await runner.scanNow();
    expect(notifier.delivered, isEmpty);
    expect((await repo.getById(task.id))!.notifiedAtUtcMs, isNull);

    // Retry succeeds -> notified_at populated
    notifier.shouldSucceed = true;
    await runner.scanNow();
    expect(notifier.delivered, hasLength(1));
    expect((await repo.getById(task.id))!.notifiedAtUtcMs, isNotNull);

    // Reschedule task -> clears notified_at -> fires again at new schedule
    currentUtc = currentUtc.add(const Duration(minutes: 5));
    await repo.updateTask(
      UpdateTaskInput(
        taskId: task.id,
        startMinute: 720,
        endMinute: 780,
      ),
    );
    expect((await repo.getById(task.id))!.notifiedAtUtcMs, isNull);

    localNow = DateTime(2026, 11, 30, 11, 55);
    await runner.scanNow();
    await runner.dispose();

    expect(notifier.delivered, hasLength(2));
  });

  test('sleep resume catches up active slots and skips already-ended slots',
      () async {
    final TaskItem endedDuringSleep = await repo.createTask(
      const CreateTaskInput(
        title: '休眠期间已结束任务',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 540,
        endMinute: 570,
        remindOffsetMinutes: 10,
      ),
    );
    final TaskItem activeOnWake = await repo.createTask(
      const CreateTaskInput(
        title: '唤醒时仍在进行任务',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 600,
        endMinute: 660,
        remindOffsetMinutes: 15,
      ),
    );

    final _FakeNotificationService notifier = _FakeNotificationService();
    final ReminderPollingRunner runner = ReminderPollingRunner(
      taskRepository: repo,
      notificationService: notifier,
      localClock: () => DateTime(2026, 11, 30, 10, 20),
      utcClock: () => currentUtc,
    );

    await runner.triggerResumeScan();
    await runner.dispose();

    expect(notifier.delivered, hasLength(1));
    expect(notifier.delivered.single.task.id, activeOnWake.id);
    expect((await repo.getById(endedDuringSleep.id))!.notifiedAtUtcMs, isNull);
    expect((await repo.getById(activeOnWake.id))!.notifiedAtUtcMs, isNotNull);
  });

  test('does not mark notified_at if schedule changed concurrently during delivery',
      () async {
    final TaskItem task = await repo.createTask(
      const CreateTaskInput(
        title: '并发改期核对测试',
        granularity: Granularity.day,
        periodKey: '2026-11-30',
        startMinute: 600,
        endMinute: 660,
        remindOffsetMinutes: 10,
      ),
    );

    final _FakeNotificationService notifier = _FakeNotificationService()
      ..onBeforeReturn = (_) async {
        // User edits startMinute while OS notification is being submitted
        await repo.updateTask(
          UpdateTaskInput(
            taskId: task.id,
            startMinute: 700,
            endMinute: 760,
          ),
        );
      };

    final ReminderPollingRunner runner = ReminderPollingRunner(
      taskRepository: repo,
      notificationService: notifier,
      localClock: () => DateTime(2026, 11, 30, 9, 55),
      utcClock: () => currentUtc,
    );

    await runner.scanNow();
    await runner.dispose();

    final TaskItem updated = (await repo.getById(task.id))!;
    expect(updated.startMinute, 700);
    expect(updated.notifiedAtUtcMs, isNull);
  });

  test('StartupCommandFormatter quotes Windows executable paths safely', () {
    expect(
      StartupCommandFormatter.quoteExecutablePath(
        r'C:\Program Files\PlanTree\plantree.exe',
      ),
      r'"C:\Program Files\PlanTree\plantree.exe"',
    );
    expect(
      StartupCommandFormatter.quoteExecutablePath(
        r'"D:\Apps\PlanTree\plantree.exe"',
      ),
      r'"D:\Apps\PlanTree\plantree.exe"',
    );
  });
}
