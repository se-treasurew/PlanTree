import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/platform/android_reminder_scheduler.dart';
import '../views/settings/settings_section_card.dart';

class AndroidReminderSettings extends StatefulWidget {
  const AndroidReminderSettings({
    super.key,
    this.permissions = const AndroidReminderPermissions(),
  });

  final AndroidReminderPermissions permissions;

  @override
  State<AndroidReminderSettings> createState() =>
      _AndroidReminderSettingsState();
}

class _AndroidReminderSettingsState extends State<AndroidReminderSettings> {
  late final AppLifecycleListener _listener;
  AndroidReminderPermissionState? _status;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: () => unawaited(_read()));
    unawaited(_read());
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  Future<void> _read() => _run(widget.permissions.status);

  Future<void> _run(
    Future<AndroidReminderPermissionState> Function() action,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final AndroidReminderPermissionState next = await action();
      if (!mounted) return;
      setState(() {
        _status = next;
        _failed = false;
      });
    } on Object {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleNotifications(bool enable) => _run(() async {
    final AndroidReminderPermissionState updated = await widget.permissions
        .setPreferences(notificationsEnabled: enable);
    if (!enable || updated.notificationsAllowed) return updated;
    return widget.permissions.request();
  });

  Future<void> _toggleExactAlarms(bool enable) => _run(() async {
    final AndroidReminderPermissionState updated = await widget.permissions
        .setPreferences(exactAlarmsEnabled: enable);
    if (enable && !updated.exactAlarmsAllowed) {
      await widget.permissions.openExactAlarmSettings();
    }
    return updated;
  });

  @override
  Widget build(BuildContext context) {
    final AndroidReminderPermissionState? status = _status;
    final bool notificationsAllowed = status?.notificationsAllowed ?? false;
    final bool notificationsActive = status?.notificationsActive ?? false;
    final bool exactAllowed = status?.exactAlarmsAllowed ?? false;
    final bool exactActive = status?.exactAlarmsActive ?? false;

    final String notificationDescription = _failed
        ? '无法更新通知设置，请在系统设置中检查。'
        : status == null
        ? '正在检查系统权限。'
        : notificationsActive
        ? '已开启，系统将提醒已保存到本机且开启提醒的日任务。'
        : !notificationsAllowed
        ? '系统通知权限未允许，开启后将引导授权。'
        : '已关闭，本机暂不发送锁屏任务提醒。';

    final String exactDescription = exactActive
        ? '已开启精确闹钟，尽量准时触发提醒。'
        : !exactAllowed
        ? '系统精确闹钟权限未允许，当前使用近似时间，开启后将前往系统设置授权。'
        : '已关闭精确闹钟，当前使用近似时间（省电模式下可能延后）。';

    return SettingsGroup(
      title: 'Android 提醒',
      children: <Widget>[
        SettingsToggleRow(
          key: const ValueKey<String>('android_reminder_notifications_toggle'),
          label: '任务通知',
          description: notificationDescription,
          value: notificationsActive,
          disabled: _busy,
          onChanged: (bool next) => unawaited(_toggleNotifications(next)),
        ),
        if (notificationsActive)
          SettingsToggleRow(
            key: const ValueKey<String>('android_reminder_exact_toggle'),
            label: '准时提醒',
            description: exactDescription,
            value: exactActive,
            disabled: _busy,
            onChanged: (bool next) => unawaited(_toggleExactAlarms(next)),
          ),
      ],
    );
  }
}
