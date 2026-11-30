import 'dart:io';

import 'package:local_notifier/local_notifier.dart';

import '../../domain/services/reminder_evaluation_service.dart';
import 'notification_service.dart';

/// Windows Toast adapter wrapping locked `local_notifier` (0.1.x).
///
/// Configures valid Windows AUMID / `appName` (`PlanTree`) with Start Menu
/// shortcut creation so desktop Toast notifications work reliably even outside
/// MSIX packaging.
class WindowsNotificationService implements NotificationService {
  WindowsNotificationService({this.appName = 'PlanTree'});

  final String appName;
  bool _initialized = false;
  void Function()? _onNotificationClicked;
  final List<LocalNotification> _activeNotifications = <LocalNotification>[];

  @override
  bool get isInitialized => _initialized;

  @override
  Future<bool> initialize({void Function()? onNotificationClicked}) async {
    _onNotificationClicked = onNotificationClicked;
    if (_initialized) {
      return true;
    }
    if (!Platform.isWindows) {
      return false;
    }
    try {
      await localNotifier.setup(
        appName: appName,
        shortcutPolicy: ShortcutPolicy.requireCreate,
      );
      _initialized = true;
      return true;
    } catch (_) {
      _initialized = false;
      return false;
    }
  }

  @override
  Future<bool> showReminder(DueReminderItem reminder) async {
    if (!Platform.isWindows) {
      return false;
    }
    if (!_initialized) {
      final bool ok = await initialize(
        onNotificationClicked: _onNotificationClicked,
      );
      if (!ok) {
        return false;
      }
    }

    final LocalNotification notification = LocalNotification(
      identifier:
          'plantree_${reminder.task.id}_${reminder.task.periodKey}_${reminder.task.startMinute}',
      title: reminder.notificationTitle,
      body: reminder.notificationBody,
    );
    notification.onClick = () {
      _onNotificationClicked?.call();
    };
    notification.onClose = (_) {
      localNotifier.removeListener(notification);
      _activeNotifications.remove(notification);
    };

    try {
      await notification.show();
      _activeNotifications.add(notification);
      return true;
    } catch (_) {
      localNotifier.removeListener(notification);
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    for (final LocalNotification item in List<LocalNotification>.of(
      _activeNotifications,
    )) {
      localNotifier.removeListener(item);
    }
    _activeNotifications.clear();
  }
}
