import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'core/config/app_env.dart';
import 'core/platform/android_app_update_gateway.dart';
import 'core/platform/android_backup_file_service.dart';
import 'core/platform/android_reminder_scheduler.dart';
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
import 'core/platform/sync_profile_store.dart';
import 'core/platform/windows_app_update_gateway.dart';
import 'core/platform/windows_desktop_lifecycle_service.dart';
import 'core/platform/windows_desktop_note_service.dart';
import 'core/platform/windows_notification_service.dart';
import 'core/platform/windows_startup_launch_service.dart';
import 'data/local/app_database.dart';
import 'data/sync/account_session_manager.dart';
import 'domain/models/app_settings.dart';
import 'domain/models/app_update_models.dart';
import 'domain/repositories/settings_repository.dart';
import 'domain/services/day_pane_layout_service.dart';
import 'presentation/desktop_note/desktop_note_app.dart';
import 'presentation/mobile/android_reminder_settings.dart';
import 'presentation/mobile/mobile_workspace.dart';
import 'presentation/providers/account_sync_providers.dart';
import 'presentation/providers/app_update_provider.dart';
import 'presentation/providers/day_view_providers.dart';
import 'presentation/providers/planning_providers.dart';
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
  final offline = await AccountWorkspace.local(database);
  final settingsRepository = offline.settings;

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
  DayPaneLayoutPrefs initialDayPaneLayout = await dayPaneLayoutStore.load();

  final AppUpdatePrefsStore appUpdatePrefsStore =
      await _createAppUpdatePrefsStore(environment);
  AppUpdatePrefs initialUpdatePrefs = environment.isSandbox
      ? const AppUpdatePrefs(autoCheckEnabled: false)
      : await appUpdatePrefsStore.load();
  final AppUpdateGateway appUpdateGateway = _createAppUpdateGateway(
    environment,
  );

  final ValueNotifier<_WorkspaceRuntime?> runtime = ValueNotifier(null);
  AccountSessionManager? accounts;
  bool isExiting = false;
  bool backgroundStarted = false;

  _WorkspaceRuntime bind(
    AccountWorkspace workspace, {
    required bool showSettings,
  }) {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        desktopLifecycleServiceProvider.overrideWithValue(lifecycleService),
        startupLaunchServiceProvider.overrideWithValue(startupLaunchService),
        taskRepositoryProvider.overrideWithValue(workspace.tasks),
        settingsRepositoryProvider.overrideWithValue(workspace.settings),
        accountSyncControllerProvider.overrideWithValue(accounts),
        planningAccountProvider.overrideWithValue(accounts?.planning),
        planningRepositoryProvider.overrideWith((ref) {
          if (workspace.backend != null) {
            ref.watch(
              accountSyncStateProvider.select((s) => s.value?.planningActive),
            );
          }
          return workspace.planning;
        }),
        if (Platform.isAndroid)
          backupFileServiceProvider.overrideWithValue(
            const AndroidBackupFileService(),
          ),
        dayPaneLayoutStoreProvider.overrideWithValue(dayPaneLayoutStore),
        dayPaneLayoutInitialPrefsProvider.overrideWithValue(
          initialDayPaneLayout,
        ),
        appUpdatePrefsStoreProvider.overrideWithValue(appUpdatePrefsStore),
        appUpdatePrefsInitialProvider.overrideWithValue(initialUpdatePrefs),
        appUpdateGatewayProvider.overrideWithValue(appUpdateGateway),
      ],
    );
    if (showSettings) {
      container
          .read(shellNavigationProvider.notifier)
          .select(AppSection.settings);
    }
    final NotificationService notifications = _createNotificationService(
      environment,
    );
    final DesktopNoteCoordinator note = DesktopNoteCoordinator(
      taskRepository: workspace.tasks,
      settingsRepository: workspace.settings,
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
        container
            .read(shellNavigationProvider.notifier)
            .select(AppSection.resolveForSettings(AppSection.day, current));
      },
    );
    return _WorkspaceRuntime(
      container,
      note,
      notifications,
      ReminderPollingRunner(
        taskRepository: workspace.tasks,
        notificationService: notifications,
      ),
      androidReminders: Platform.isAndroid
          ? AndroidReminderScheduler(
              taskRepository: workspace.tasks,
              workspaceId: workspace.id ?? environment.databaseName,
            )
          : null,
    );
  }

  void startBackground(_WorkspaceRuntime active, {required bool silent}) {
    if (isExiting || !identical(runtime.value, active)) return;
    active.start(silent: silent, lifecycle: lifecycleService);
  }

  Future<void> changeWorkspace(AccountWorkspace workspace) async {
    if (isExiting) throw StateError('应用正在退出');
    initialDayPaneLayout = await dayPaneLayoutStore.load();
    if (!environment.isSandbox) {
      initialUpdatePrefs = await appUpdatePrefsStore.load();
    }
    final _WorkspaceRuntime next = bind(workspace, showSettings: true);
    final _WorkspaceRuntime? previous = runtime.value;
    await previous?.stop(clearAndroidReminders: true);
    await desktopNoteService.hide();
    if (isExiting) {
      next.container.dispose();
      throw StateError('应用正在退出');
    }
    runtime.value = null;
    // Let the old close-handler widget unregister before mounting the new one.
    await WidgetsBinding.instance.endOfFrame;
    previous?.container.dispose();
    if (isExiting) {
      next.container.dispose();
      throw StateError('应用正在退出');
    }
    runtime.value = next;
    if (backgroundStarted) startBackground(next, silent: true);
  }

  AccountWorkspace initial = offline;
  try {
    final SyncProfileStore store = await SyncProfileStore.forEnvironment(
      environment,
    );
    accounts = AccountSessionManager(
      environment: environment,
      store: store,
      offline: offline,
      onWorkspace: changeWorkspace,
    );
    initial = await accounts.initialize();
  } on Object {
    // A damaged optional profile cannot prevent access to the local planner.
    await accounts?.close();
    accounts = null;
  }
  runtime.value = bind(initial, showSettings: false);

  final AppLifecycleListener? mobileLifecycle = Platform.isAndroid
      ? AppLifecycleListener(
          onResume: () {
            unawaited(accounts?.setNetworkActive(true));
            unawaited(
              runtime.value?.androidReminders?.refresh().catchError(
                (Object _) {},
              ),
            );
          },
          onPause: () => unawaited(accounts?.setNetworkActive(false)),
        )
      : null;

  await lifecycleService.initialize(
    startMinimized: startMinimized,
    onSystemResume: () {
      final _WorkspaceRuntime? active = runtime.value;
      if (active == null) return;
      active.container.invalidate(localCalendarDayProvider);
      unawaited(active.reminders.triggerResumeScan());
      unawaited(active.note.checkDateRollover());
      unawaited(accounts?.syncNow());
    },
    onToggleDesktopNote: () =>
        unawaited(runtime.value?.note.toggleNoteEnabled()),
    onBeforeExit: () async {
      isExiting = true;
      mobileLifecycle?.dispose();
      final _WorkspaceRuntime? active = runtime.value;
      await active?.stop();
      // Cancel all Riverpod StreamProvider subscriptions (including streams
      // automatically paused by Riverpod 3 when switching away from Day View)
      // before closing Drift so StreamQueryStore.close() completes immediately
      // instead of hanging until timeout.
      active?.container.dispose();
      await accounts?.close();
      await database.close();
    },
  );

  runApp(
    ValueListenableBuilder<_WorkspaceRuntime?>(
      valueListenable: runtime,
      builder:
          (BuildContext context, _WorkspaceRuntime? active, Widget? child) {
            if (active == null) return const SizedBox.shrink();
            return UncontrolledProviderScope(
              key: ObjectKey(active),
              container: active.container,
              child: PlanTreeApp(
                workspace: Platform.isAndroid
                    ? const MobileWorkspace(
                        platformSettings: AndroidReminderSettings(),
                      )
                    : null,
              ),
            );
          },
    ),
  );

  void launchBackgroundServices() {
    final _WorkspaceRuntime? active = runtime.value;
    if (isExiting || active == null) return;
    backgroundStarted = true;
    startBackground(active, silent: startMinimized);
    unawaited(_syncStartupSettings(settingsRepository, startupLaunchService));
    accounts?.start();
  }

  // On `--minimized` launches, start desktop note & reminder polling right away
  // so enabled desktop notes appear on Windows login while main panel stays in
  // the tray. On interactive launches, defer non-UI COM/note engine startup
  // until right after the first frame settles.
  if (startMinimized) {
    launchBackgroundServices();
  } else {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Timer(const Duration(milliseconds: 300), () {
        if (!isExiting) {
          unawaited(appUpdateGateway.cleanupStaleTempFiles());
          launchBackgroundServices();
        }
      });
    });
  }
}

Future<AppUpdatePrefsStore> _createAppUpdatePrefsStore(
  AppEnvironment environment,
) async {
  if (Platform.isWindows) {
    return FileAppUpdatePrefsStore(
      file: environment.sandboxPreferenceFile('update_prefs.json'),
    );
  }
  if (Platform.isAndroid) {
    final Directory support = await getApplicationSupportDirectory();
    return FileAppUpdatePrefsStore(
      file: File('${support.path}${Platform.pathSeparator}update_prefs.json'),
    );
  }
  return InMemoryAppUpdatePrefsStore();
}

AppUpdateGateway _createAppUpdateGateway(AppEnvironment environment) {
  if (kIsWeb || environment.isSandbox) return const NoopAppUpdateGateway();
  if (Platform.isWindows) return WindowsAppUpdateGateway();
  if (Platform.isAndroid) return AndroidAppUpdateGateway();
  return const NoopAppUpdateGateway();
}

Future<void> _syncStartupSettings(
  SettingsRepository settingsRepository,
  StartupLaunchService startupLaunchService,
) async {
  try {
    final AppSettings initialSettings = await settingsRepository.getSettings();
    await startupLaunchService.initialize();
    await startupLaunchService.syncIfEnabled(
      persistedEnabled: initialSettings.launchAtStartupEnabled,
    );
  } catch (_) {
    // Non-fatal: startup sync can be retried from Settings.
  }
}

Future<void> _startReminders(
  _WorkspaceRuntime active,
  DesktopLifecycleService lifecycleService,
) async {
  try {
    await active.notifications.initialize(
      onNotificationClicked: () =>
          unawaited(lifecycleService.showAndFocusWindow()),
    );
  } catch (_) {
    // Non-fatal: ReminderPollingRunner retries initialization on later scans.
  }

  await active.reminders.start();
}

class _WorkspaceRuntime {
  _WorkspaceRuntime(
    this.container,
    this.note,
    this.notifications,
    this.reminders, {
    this.androidReminders,
  });

  final ProviderContainer container;
  final DesktopNoteCoordinator note;
  final NotificationService notifications;
  final ReminderPollingRunner reminders;
  final AndroidReminderScheduler? androidReminders;
  Future<void>? _noteOpening;
  Future<void>? _remindersOpening;

  void start({
    required bool silent,
    required DesktopLifecycleService lifecycle,
  }) {
    unawaited(
      _noteOpening ??= note
          .start(silentStartup: silent)
          .catchError((Object _) {}),
    );
    unawaited(
      _remindersOpening ??=
          (androidReminders?.start() ?? _startReminders(this, lifecycle))
              .catchError((Object _) {}),
    );
  }

  Future<void> stop({bool clearAndroidReminders = false}) async {
    await _noteOpening;
    await _remindersOpening;
    await note.dispose();
    await reminders.dispose();
    await androidReminders?.close(clear: clearAndroidReminders);
  }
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
