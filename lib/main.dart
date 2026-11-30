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

  final AppSettings initialSettings = await settingsRepository.getSettings();
  await startupLaunchService.initialize();
  await startupLaunchService.syncIfEnabled(
    persistedEnabled: initialSettings.launchAtStartupEnabled,
  );
  await notificationService.initialize(
    onNotificationClicked: () => unawaited(lifecycleService.showAndFocusWindow()),
  );

  await lifecycleService.initialize(
    startMinimized: startMinimized,
    onSystemResume: () => unawaited(reminderPollingRunner.triggerResumeScan()),
    onBeforeExit: () async {
      await reminderPollingRunner.dispose();
      await database.close();
    },
  );

  unawaited(reminderPollingRunner.start());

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
