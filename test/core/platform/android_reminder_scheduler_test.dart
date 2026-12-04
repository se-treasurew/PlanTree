import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/android_reminder_scheduler.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('test/plantree/reminders');
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'publishes future and cross-midnight reminders for the active workspace',
    () async {
      final List<MethodCall> calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call);
        return null;
      });
      final _Tasks tasks = _Tasks(<TaskItem>[
        _task('first'),
        _task('expired', day: '2026-12-01'),
        _task('done', status: TaskStatus.done),
        _task('canceled', status: TaskStatus.cancelled),
        _task('deleted').copyWith(deletedAtUtcMs: 1),
        _task('already notified').copyWith(notifiedAtUtcMs: 1),
      ]);
      addTearDown(tasks.close);
      final AndroidReminderScheduler scheduler = AndroidReminderScheduler(
        taskRepository: tasks,
        workspaceId: 'accountA',
        channel: channel,
        localClock: () => DateTime(2026, 12, 2, 22),
      );
      await scheduler.start();
      final Map<Object?, Object?> initial =
          calls.single.arguments as Map<Object?, Object?>;
      expect(calls.single.method, 'replace');
      expect(initial['workspace_id'], 'accountA');
      final Map<Object?, Object?> reminder = _singleReminder(initial);
      expect(reminder['title'], 'first');
      expect(
        reminder['at'],
        DateTime(2026, 12, 2, 23, 40).millisecondsSinceEpoch,
      );
      expect(
        reminder['expires_at'],
        DateTime(2026, 12, 3, 0, 40).millisecondsSinceEpoch,
      );

      final Completer<void> changePublished = Completer<void>();
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call);
        if (!changePublished.isCompleted) changePublished.complete();
        return null;
      });
      tasks.replace(<TaskItem>[_task('first').copyWith(startMinute: 20)]);
      await changePublished.future;
      final Map<Object?, Object?> changed = _singleReminder(
        calls.last.arguments as Map<Object?, Object?>,
      );
      expect(changed['id'], isNot(reminder['id']));
      expect(changed['task_key'], reminder['task_key']);
      expect(
        changed['at'],
        DateTime(2026, 12, 2, 23, 50).millisecondsSinceEpoch,
      );

      await scheduler.close();
      expect(calls.any((MethodCall call) => call.method == 'clear'), isFalse);
    },
  );

  test('account switch clears after an in-flight old plan and cannot publish again', () async {
    final _Tasks tasks = _Tasks(<TaskItem>[_task('old private task')]);
    addTearDown(tasks.close);
    final Completer<void> writing = Completer<void>();
    final Completer<void> finishWrite = Completer<void>();
    final List<String> methods = <String>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      methods.add(call.method);
      if (call.method == 'replace') {
        writing.complete();
        await finishWrite.future;
      }
      return null;
    });
    final AndroidReminderScheduler scheduler = AndroidReminderScheduler(
      taskRepository: tasks,
      workspaceId: 'old-account',
      channel: channel,
      localClock: () => DateTime(2026, 12, 2, 22),
    );
    final Future<void> started = scheduler.start();
    await writing.future;
    final Future<void> closed = scheduler.close(clear: true);
    tasks.replace(<TaskItem>[_task('late edit')]);
    expect(methods, <String>['replace']);
    finishWrite.complete();
    await started;
    await closed;
    await scheduler.refresh();
    expect(methods, <String>['replace', 'clear']);
  });

  test(
    'reports notification and exact alarm permissions independently and updates toggles',
    () async {
      final List<MethodCall> calls = <MethodCall>[];
      bool notificationsAllowed = false;
      bool notificationsEnabled = true;
      bool exactAlarmsAllowed = false;
      bool exactAlarmsEnabled = true;
      messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call);
        switch (call.method) {
          case 'exactAlarmSettings':
          case 'notificationSettings':
            return null;
          case 'requestPermission':
            notificationsAllowed = true;
          case 'setPreferences':
            final Map<Object?, Object?> args =
                call.arguments as Map<Object?, Object?>;
            if (args['notifications_enabled'] is bool) {
              notificationsEnabled = args['notifications_enabled']! as bool;
            }
            if (args['exact_alarms_enabled'] is bool) {
              exactAlarmsEnabled = args['exact_alarms_enabled']! as bool;
            }
        }
        return <String, bool>{
          'notifications_allowed': notificationsAllowed,
          'exact_alarms_allowed': exactAlarmsAllowed,
          'notifications_enabled': notificationsEnabled,
          'exact_alarms_enabled': exactAlarmsEnabled,
        };
      });
      const AndroidReminderPermissions permissions = AndroidReminderPermissions(
        channel: channel,
      );
      expect((await permissions.status()).notificationsActive, isFalse);
      final AndroidReminderPermissionState granted = await permissions
          .request();
      expect(granted.notificationsActive, isTrue);
      expect(granted.exactAlarmsActive, isFalse);
      await permissions.openExactAlarmSettings();
      exactAlarmsAllowed = true;
      final AndroidReminderPermissionState exactDisabled = await permissions
          .setPreferences(exactAlarmsEnabled: false);
      expect(exactDisabled.exactAlarmsAllowed, isTrue);
      expect(exactDisabled.exactAlarmsEnabled, isFalse);
      expect(exactDisabled.exactAlarmsActive, isFalse);
      final AndroidReminderPermissionState notificationsDisabled =
          await permissions.setPreferences(notificationsEnabled: false);
      expect(notificationsDisabled.notificationsAllowed, isTrue);
      expect(notificationsDisabled.notificationsEnabled, isFalse);
      expect(notificationsDisabled.notificationsActive, isFalse);
      expect(
        calls.map((MethodCall call) => call.method).toList(),
        <String>[
          'permission',
          'requestPermission',
          'exactAlarmSettings',
          'setPreferences',
          'setPreferences',
        ],
      );
    },
  );
}

Map<Object?, Object?> _singleReminder(Map<Object?, Object?> plan) =>
    (plan['reminders']! as List<Object?>).single! as Map<Object?, Object?>;

TaskItem _task(
  String id, {
  String day = '2026-12-03',
  TaskStatus status = TaskStatus.todo,
}) => TaskItem(
  id: id,
  title: id,
  granularity: Granularity.day,
  periodKey: day,
  originalPeriodKey: day,
  startMinute: 10,
  endMinute: 40,
  remindOffsetMinutes: 30,
  status: status,
  createdAtUtcMs: 100,
  updatedAtUtcMs: 100,
);

class _Tasks implements TaskRepository {
  _Tasks(this._items);

  List<TaskItem> _items;
  final StreamController<List<TaskItem>> _watch =
      StreamController<List<TaskItem>>.broadcast();

  void replace(List<TaskItem> items) {
    _items = items;
    _watch.add(items);
  }

  Future<void> close() => _watch.close();

  @override
  Future<List<TaskItem>> getAllLive() async => _items;

  @override
  Stream<List<TaskItem>> watchAllLive() => _watch.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
