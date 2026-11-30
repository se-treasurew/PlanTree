import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/platform/desktop_lifecycle_service.dart';
import 'core/platform/noop_desktop_lifecycle_service.dart';
import 'core/platform/notification_service.dart';
import 'core/platform/reminder_polling_runner.dart';
import 'core/platform/startup_launch_service.dart';
import 'core/platform/windows_desktop_lifecycle_service.dart';
import 'core/platform/windows_notification_service.dart';
import 'core/platform/windows_startup_launch_service.dart';
import 'data/local/app_database.dart';
import 'data/repositories/local_settings_repository.dart';
import 'data/repositories/local_task_repository.dart';
import 'domain/models/app_settings.dart';
import 'domain/repositories/settings_repository.dart';
import 'domain/repositories/task_repository.dart';
import 'presentation/providers/repository_providers.dart';
import 'presentation/providers/shell_navigation_provider.dart';
import 'presentation/providers/workspace_providers.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  final AppDatabase database = AppDatabase.defaults();
  final TaskRepository taskRepository = LocalTaskRepository(database);
  final SettingsRepository settingsRepository = LocalSettingsRepository(
    database,
  );

  final bool startMinimized = DesktopStartupPolicy.hasMinimizedArg(args);
  final DesktopLifecycleService lifecycleService = _createLifecycleService();
  final StartupLaunchService startupLaunchService =
      _createStartupLaunchService();
  final NotificationService notificationService = _createNotificationService();
  final ReminderPollingRunner reminderPollingRunner = ReminderPollingRunner(
    taskRepository: taskRepository,
    notificationService: notificationService,
  );

  await lifecycleService.initialize(
    startMinimized: startMinimized,
    onSystemResume: () => unawaited(reminderPollingRunner.triggerResumeScan()),
    onBeforeExit: () async {
      await reminderPollingRunner.dispose();
      await database.close();
    },
  );

  runApp(
    ProviderScope(
      overrides: [
        desktopLifecycleServiceProvider.overrideWithValue(lifecycleService),
        startupLaunchServiceProvider.overrideWithValue(startupLaunchService),
        taskRepositoryProvider.overrideWithValue(taskRepository),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
      ],
      child: const PlanTreeApp(),
    ),
  );

  // Initialize non-UI OS services asynchronously after runApp so WinToast/COM
  // or registry I/O can never block or delay first window presentation.
  unawaited(
    _startBackgroundServices(
      settingsRepository: settingsRepository,
      startupLaunchService: startupLaunchService,
      notificationService: notificationService,
      reminderPollingRunner: reminderPollingRunner,
      lifecycleService: lifecycleService,
    ),
  );
}

Future<void> _startBackgroundServices({
  required SettingsRepository settingsRepository,
  required StartupLaunchService startupLaunchService,
  required NotificationService notificationService,
  required ReminderPollingRunner reminderPollingRunner,
  required DesktopLifecycleService lifecycleService,
}) async {
  try {
    final AppSettings initialSettings = await settingsRepository.getSettings();
    await startupLaunchService.initialize();
    await startupLaunchService.syncIfEnabled(
      persistedEnabled: initialSettings.launchAtStartupEnabled,
    );
  } catch (_) {
    // Non-fatal: startup sync can be retried from Settings.
  }

  try {
    await notificationService.initialize(
      onNotificationClicked: () =>
          unawaited(lifecycleService.showAndFocusWindow()),
    );
  } catch (_) {
    // Non-fatal: ReminderPollingRunner retries initialization on later scans.
  }

  await reminderPollingRunner.start();
}

DesktopLifecycleService _createLifecycleService() {
  if (!kIsWeb && Platform.isWindows) {
    return WindowsDesktopLifecycleService();
  }
  return NoopDesktopLifecycleService();
}

StartupLaunchService _createStartupLaunchService() {
  if (!kIsWeb && Platform.isWindows) {
    return WindowsStartupLaunchService();
  }
  return NoopStartupLaunchService();
}

NotificationService _createNotificationService() {
  if (!kIsWeb && Platform.isWindows) {
    return WindowsNotificationService();
  }
  return NoopNotificationService();
}
