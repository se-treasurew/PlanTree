import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/config/app_env.dart';
import 'core/platform/app_update_gateway.dart';
import 'core/platform/app_update_prefs_store.dart';
import 'core/platform/day_pane_layout_store.dart';
import 'core/platform/desktop_lifecycle_service.dart';
import 'core/platform/desktop_note_bounds_store.dart';
import 'core/platform/desktop_note_coordinator.dart';
import 'core/platform/desktop_note_service.dart';
import 'core/platform/noop_desktop_lifecycle_service.dart';
import 'core/platform/notification_service.dart';
import 'core/platform/reminder_polling_runner.dart';
import 'core/platform/startup_launch_service.dart';
import 'core/platform/windows_app_update_gateway.dart';
import 'core/platform/windows_desktop_lifecycle_service.dart';
import 'core/platform/windows_desktop_note_service.dart';
import 'core/platform/windows_notification_service.dart';
import 'core/platform/windows_startup_launch_service.dart';
import 'data/local/app_database.dart';
import 'data/repositories/local_settings_repository.dart';
import 'data/repositories/local_task_repository.dart';
import 'domain/models/app_settings.dart';
import 'domain/models/app_update_models.dart';
import 'domain/repositories/settings_repository.dart';
import 'domain/repositories/task_repository.dart';
import 'domain/services/day_pane_layout_service.dart';
import 'presentation/desktop_note/desktop_note_app.dart';
import 'presentation/providers/app_update_provider.dart';
import 'presentation/providers/day_view_providers.dart';
import 'presentation/providers/repository_providers.dart';
import 'presentation/providers/shell_navigation_provider.dart';
import 'presentation/providers/workspace_providers.dart';

/// Custom Dart entrypoint executed inside the secondary Win32
/// `DesktopNoteWindow` Flutter engine.
@pragma('vm:entry-point')
Future<void> desktopNoteMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DesktopNoteApp());
}

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  final AppEnvironment environment = AppEnvironment.current();
  final AppDatabase database = AppDatabase.defaults(
    name: environment.databaseName,
  );
  final TaskRepository taskRepository = LocalTaskRepository(database);
  final SettingsRepository settingsRepository = LocalSettingsRepository(
    database,
  );

  // Pre-warm Drift's background isolate and SQLite connection concurrently
  // with initial Flutter setup so first-frame data resolves faster.
  unawaited(
    settingsRepository.getSettings().catchError((_) => AppSettings.defaults),
  );

  final bool startMinimized = DesktopStartupPolicy.hasMinimizedArg(args);
  final DesktopLifecycleService lifecycleService = _createLifecycleService();
  final DesktopNoteService desktopNoteService = _createDesktopNoteService();
  final DesktopNoteBoundsStore boundsStore = _createBoundsStore(environment);
  final StartupLaunchService startupLaunchService = _createStartupLaunchService(
    environment,
  );
  final NotificationService notificationService = _createNotificationService(
    environment,
  );
  final ReminderPollingRunner reminderPollingRunner = ReminderPollingRunner(
    taskRepository: taskRepository,
    notificationService: notificationService,
  );

  if (lifecycleService is WindowsDesktopLifecycleService &&
      desktopNoteService is WindowsDesktopNoteService) {
    lifecycleService.setExtraHostMethodHandler(
      desktopNoteService.handleHostMethodCall,
    );
  }

  final DayPaneLayoutStore dayPaneLayoutStore = Platform.isWindows
      ? FileDayPaneLayoutStore(
          file: environment.sandboxPreferenceFile('day_pane_layout.json'),
        )
      : InMemoryDayPaneLayoutStore();
  final DayPaneLayoutPrefs initialDayPaneLayout =
      await dayPaneLayoutStore.load();

  final AppUpdatePrefsStore appUpdatePrefsStore = Platform.isWindows
      ? FileAppUpdatePrefsStore(
          file: environment.sandboxPreferenceFile('update_prefs.json'),
        )
      : InMemoryAppUpdatePrefsStore();
  final AppUpdatePrefs initialUpdatePrefs = environment.isSandbox
      ? const AppUpdatePrefs(autoCheckEnabled: false)
      : await appUpdatePrefsStore.load();
  final AppUpdateGateway appUpdateGateway =
      (!kIsWeb && Platform.isWindows && !environment.isSandbox)
      ? WindowsAppUpdateGateway()
      : const NoopAppUpdateGateway();

  final ProviderContainer container = ProviderContainer(
    overrides: [
      desktopLifecycleServiceProvider.overrideWithValue(lifecycleService),
      startupLaunchServiceProvider.overrideWithValue(startupLaunchService),
      taskRepositoryProvider.overrideWithValue(taskRepository),
      settingsRepositoryProvider.overrideWithValue(settingsRepository),
      dayPaneLayoutStoreProvider.overrideWithValue(dayPaneLayoutStore),
      dayPaneLayoutInitialPrefsProvider
          .overrideWithValue(initialDayPaneLayout),
      appUpdatePrefsStoreProvider.overrideWithValue(appUpdatePrefsStore),
      appUpdatePrefsInitialProvider.overrideWithValue(initialUpdatePrefs),
      appUpdateGatewayProvider.overrideWithValue(appUpdateGateway),
    ],
  );

  final DesktopNoteCoordinator desktopNoteCoordinator = DesktopNoteCoordinator(
    taskRepository: taskRepository,
    settingsRepository: settingsRepository,
    noteService: desktopNoteService,
    boundsStore: boundsStore,
    lifecycleService: lifecycleService,
    onOpenDayViewInMainPanel: (DateTime? targetDate) {
      if (targetDate != null) {
        container.read(selectedDateProvider.notifier).selectDate(targetDate);
      } else {
        container.read(selectedDateProvider.notifier).goToToday();
      }
      final AppSettings current =
          container.read(appSettingsStreamProvider).value ??
              AppSettings.defaults;
      final AppSection target = AppSection.resolveForSettings(
        AppSection.day,
        current,
      );
      container.read(shellNavigationProvider.notifier).select(target);
    },
  );

  bool isExiting = false;

  await lifecycleService.initialize(
    startMinimized: startMinimized,
    onSystemResume: () {
      unawaited(reminderPollingRunner.triggerResumeScan());
      unawaited(desktopNoteCoordinator.checkDateRollover());
    },
    onToggleDesktopNote: () =>
        unawaited(desktopNoteCoordinator.toggleNoteEnabled()),
    onBeforeExit: () async {
      isExiting = true;
      await desktopNoteCoordinator.dispose();
      await reminderPollingRunner.dispose();
      // Cancel all Riverpod StreamProvider subscriptions (including streams
      // automatically paused by Riverpod 3 when switching away from Day View)
      // before closing Drift so StreamQueryStore.close() completes immediately
      // instead of hanging until timeout.
      container.dispose();
      await database.close();
    },
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const PlanTreeApp(),
    ),
  );

  void launchBackgroundServices() {
    if (isExiting) {
      return;
    }
    unawaited(desktopNoteCoordinator.start(silentStartup: startMinimized));
    unawaited(
      _startBackgroundServices(
        settingsRepository: settingsRepository,
        startupLaunchService: startupLaunchService,
        notificationService: notificationService,
        reminderPollingRunner: reminderPollingRunner,
        lifecycleService: lifecycleService,
        shouldAbort: () => isExiting,
      ),
    );
  }

  // On `--minimized` launches, start desktop note & reminder polling right away
  // so enabled desktop notes appear on Windows login while main panel stays in
  // the tray. On interactive launches, defer non-UI COM/note engine startup
  // until right after the first frame settles.
  if (startMinimized) {
    launchBackgroundServices();
  } else {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Timer(const Duration(milliseconds: 120), () {
        if (!isExiting) {
          unawaited(desktopNoteCoordinator.start(silentStartup: false));
        }
      });
      Timer(const Duration(milliseconds: 300), () {
        if (!isExiting) {
          unawaited(appUpdateGateway.cleanupStaleTempFiles());
          unawaited(
            _startBackgroundServices(
              settingsRepository: settingsRepository,
              startupLaunchService: startupLaunchService,
              notificationService: notificationService,
              reminderPollingRunner: reminderPollingRunner,
              lifecycleService: lifecycleService,
              shouldAbort: () => isExiting,
            ),
          );
        }
      });
    });
  }
}

Future<void> _startBackgroundServices({
  required SettingsRepository settingsRepository,
  required StartupLaunchService startupLaunchService,
  required NotificationService notificationService,
  required ReminderPollingRunner reminderPollingRunner,
  required DesktopLifecycleService lifecycleService,
  required bool Function() shouldAbort,
}) async {
  if (shouldAbort()) {
    return;
  }
  try {
    final AppSettings initialSettings = await settingsRepository.getSettings();
    if (shouldAbort()) {
      return;
    }
    await startupLaunchService.initialize();
    if (shouldAbort()) {
      return;
    }
    await startupLaunchService.syncIfEnabled(
      persistedEnabled: initialSettings.launchAtStartupEnabled,
    );
  } catch (_) {
    // Non-fatal: startup sync can be retried from Settings.
  }

  if (shouldAbort()) {
    return;
  }
  try {
    await notificationService.initialize(
      onNotificationClicked: () =>
          unawaited(lifecycleService.showAndFocusWindow()),
    );
  } catch (_) {
    // Non-fatal: ReminderPollingRunner retries initialization on later scans.
  }

  if (shouldAbort()) {
    return;
  }
  await reminderPollingRunner.start();
}

DesktopLifecycleService _createLifecycleService() {
  if (!kIsWeb && Platform.isWindows) {
    return WindowsDesktopLifecycleService();
  }
  return NoopDesktopLifecycleService();
}

DesktopNoteService _createDesktopNoteService() {
  if (!kIsWeb && Platform.isWindows) {
    return WindowsDesktopNoteService();
  }
  return NoopDesktopNoteService();
}

DesktopNoteBoundsStore _createBoundsStore(AppEnvironment environment) {
  if (!kIsWeb && Platform.isWindows) {
    return FileDesktopNoteBoundsStore(
      filePathOverride: environment
          .sandboxPreferenceFile('desktop_note_window.json')
          ?.path,
    );
  }
  return InMemoryDesktopNoteBoundsStore();
}

StartupLaunchService _createStartupLaunchService(AppEnvironment environment) {
  if (!kIsWeb && Platform.isWindows && !environment.isSandbox) {
    return WindowsStartupLaunchService();
  }
  return NoopStartupLaunchService();
}

NotificationService _createNotificationService(AppEnvironment environment) {
  if (!kIsWeb && Platform.isWindows && !environment.isSandbox) {
    return WindowsNotificationService();
  }
  return NoopNotificationService();
}
