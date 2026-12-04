import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../../domain/models/task_item.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/reminder_evaluation_service.dart';

const MethodChannel _androidReminders = MethodChannel(
  'com.plantree.app/reminders',
);

/// Keeps the Android system's active reminder plan tied to one local workspace.
class AndroidReminderScheduler {
  AndroidReminderScheduler({
    required this.taskRepository,
    required this.workspaceId,
    DateTime Function()? localClock,
    this.channel = _androidReminders,
  }) : _clock = localClock ?? DateTime.now;

  final TaskRepository taskRepository;
  final String workspaceId;
  final MethodChannel channel;
  final DateTime Function() _clock;

  StreamSubscription<List<TaskItem>>? _subscription;
  Future<void> _queue = Future<void>.value();
  Future<void>? _closing;

  Future<void> start() async {
    if (_subscription != null || _closing != null) return;
    _subscription = taskRepository.watchAllLive().listen(
      (List<TaskItem> _) => unawaited(refresh().catchError((Object _) {})),
      onError: (Object _) {},
    );
    await refresh();
  }

  Future<void> refresh() {
    if (_closing != null) return Future<void>.value();
    return _enqueue(() async {
      final List<TaskItem> tasks = await taskRepository.getAllLive();
      await _publish(tasks);
    });
  }

  Future<void> _publish(List<TaskItem> tasks) async {
    if (_closing != null) return;
    await channel.invokeMethod<void>('replace', <String, Object?>{
      'workspace_id': workspaceId,
      'reminders': _buildPlan(tasks),
    });
  }

  List<Map<String, Object?>> _buildPlan(List<TaskItem> tasks) {
    final List<DueReminderItem> plan = const ReminderEvaluationService()
        .planReminders(candidates: tasks, localNow: _clock());
    return plan
        .map((DueReminderItem reminder) {
          final TaskItem task = reminder.task;
          final String identity = jsonEncode(<Object?>[
            workspaceId,
            task.id,
            task.periodKey,
            task.startMinute,
            task.remindOffsetMinutes,
          ]);
          return <String, Object?>{
            'id': sha256.convert(utf8.encode(identity)).toString(),
            'task_key': sha256
                .convert(
                  utf8.encode(jsonEncode(<String>[workspaceId, task.id])),
                )
                .toString(),
            'at': reminder.triggerLocal.millisecondsSinceEpoch,
            'expires_at': reminder.endLocal.millisecondsSinceEpoch,
            'day': task.periodKey,
            'start_minute': task.startMinute,
            'end_minute': task.endMinute,
            'offset_minutes': task.remindOffsetMinutes,
            'title': reminder.notificationTitle,
            'body': reminder.notificationBody,
          };
        })
        .toList(growable: false);
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final Future<void> result = _queue.then((_) => operation());
    _queue = result.catchError((Object _) {});
    return result;
  }

  Future<void> close({bool clear = false}) => _closing ??= _close(clear);

  Future<void> _close(bool clear) async {
    await _subscription?.cancel();
    await _queue;
    if (clear) {
      await channel.invokeMethod<void>('clear', <String, Object?>{
        'workspace_id': workspaceId,
      });
    }
  }
}

class AndroidReminderPermissionState {
  const AndroidReminderPermissionState({
    required this.notificationsAllowed,
    required this.exactAlarmsAllowed,
    this.notificationsEnabled = true,
    this.exactAlarmsEnabled = true,
  });

  final bool notificationsAllowed;
  final bool exactAlarmsAllowed;
  final bool notificationsEnabled;
  final bool exactAlarmsEnabled;

  bool get notificationsActive => notificationsAllowed && notificationsEnabled;
  bool get exactAlarmsActive => exactAlarmsAllowed && exactAlarmsEnabled;
}

class AndroidReminderPermissions {
  const AndroidReminderPermissions({this.channel = _androidReminders});

  final MethodChannel channel;

  Future<AndroidReminderPermissionState> status() => _status('permission');

  Future<AndroidReminderPermissionState> request() =>
      _status('requestPermission');

  Future<AndroidReminderPermissionState> setPreferences({
    bool? notificationsEnabled,
    bool? exactAlarmsEnabled,
  }) => _status('setPreferences', <String, Object?>{
    'notifications_enabled': notificationsEnabled,
    'exact_alarms_enabled': exactAlarmsEnabled,
  });

  Future<void> openNotificationSettings() =>
      channel.invokeMethod<void>('notificationSettings');

  Future<void> openExactAlarmSettings() =>
      channel.invokeMethod<void>('exactAlarmSettings');

  Future<AndroidReminderPermissionState> _status(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    final Map<String, Object?>? flags = await channel
        .invokeMapMethod<String, Object?>(method, arguments);
    return AndroidReminderPermissionState(
      notificationsAllowed: flags?['notifications_allowed'] == true,
      exactAlarmsAllowed: flags?['exact_alarms_allowed'] == true,
      notificationsEnabled: flags?['notifications_enabled'] != false,
      exactAlarmsEnabled: flags?['exact_alarms_enabled'] != false,
    );
  }
}
