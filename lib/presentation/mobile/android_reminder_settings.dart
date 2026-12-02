import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/platform/android_reminder_scheduler.dart';
import '../views/settings/settings_section_card.dart';
import '../widgets/linear_surface_button.dart';

class AndroidReminderSettings extends StatefulWidget {
  const AndroidReminderSettings({super.key});

  @override
  State<AndroidReminderSettings> createState() =>
      _AndroidReminderSettingsState();
}

class _AndroidReminderSettingsState extends State<AndroidReminderSettings> {
  final AndroidReminderPermissions _permissions =
      const AndroidReminderPermissions();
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

  Future<void> _read({bool request = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final AndroidReminderPermissionState next = await (request
          ? _permissions.request()
          : _permissions.status());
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

  Future<void> _exactAccess() async {
    try {
      await _permissions.openExactAlarmSettings();
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = _status?.notificationsAllowed ?? false;
    final bool exact = _status?.exactAlarmsAllowed ?? false;
    return SettingsGroup(
      title: 'Android 提醒',
      children: <Widget>[
        SettingsActionRow(
          label: '任务通知',
          description: _failed
              ? '无法读取通知权限，请在系统设置中检查。'
              : _status == null
              ? '正在检查系统权限。'
              : enabled
              ? '系统将提醒已保存到本机且开启提醒的日任务。'
              : '允许通知后，才能在锁屏时接收提醒。',
          trailing: LinearSurfaceButton(
            label: enabled ? '已允许' : '允许通知',
            onTap: _busy || enabled
                ? null
                : () => unawaited(_read(request: true)),
          ),
        ),
        if (enabled)
          SettingsActionRow(
            label: '准时提醒',
            description: exact ? '已获准使用精确闹钟。' : '使用近似时间，省电模式下可能延后。',
            trailing: LinearSurfaceButton(
              label: exact ? '按时提醒已启用' : '系统设置',
              onTap: exact ? null : () => unawaited(_exactAccess()),
            ),
          ),
      ],
    );
  }
}
