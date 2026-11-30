import '../../domain/services/reminder_evaluation_service.dart';

/// Platform-agnostic contract for submitting local OS task reminder
/// notifications.
abstract class NotificationService {
  bool get isInitialized;

  Future<bool> initialize({void Function()? onNotificationClicked});

  /// Submits a single system notification. Returns `true` ONLY when delivery
  /// to the OS notification pipeline succeeded; returns `false` on failure so
  /// the caller leaves `notified_at` unset for later retry.
  Future<bool> showReminder(DueReminderItem reminder);

  Future<void> dispose();
}

/// Safe fallback implementation for tests and unsupported platforms.
class NoopNotificationService implements NotificationService {
  @override
  bool get isInitialized => false;

  @override
  Future<bool> initialize({void Function()? onNotificationClicked}) async {
    return false;
  }

  @override
  Future<bool> showReminder(DueReminderItem reminder) async => false;

  @override
  Future<void> dispose() async {}
}
