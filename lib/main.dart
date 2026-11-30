import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/platform/desktop_lifecycle_service.dart';
import 'core/platform/noop_desktop_lifecycle_service.dart';
import 'core/platform/windows_desktop_lifecycle_service.dart';
import 'data/local/app_database.dart';
import 'data/repositories/local_settings_repository.dart';
import 'data/repositories/local_task_repository.dart';
import 'domain/repositories/settings_repository.dart';
import 'domain/repositories/task_repository.dart';
import 'presentation/providers/repository_providers.dart';
import 'presentation/providers/shell_navigation_provider.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  final AppDatabase database = AppDatabase.defaults();
  final TaskRepository taskRepository = LocalTaskRepository(database);
  final SettingsRepository settingsRepository = LocalSettingsRepository(
    database,
  );

  final bool startMinimized = DesktopStartupPolicy.hasMinimizedArg(args);
  final DesktopLifecycleService lifecycleService = _createLifecycleService();

  await lifecycleService.initialize(
    startMinimized: startMinimized,
    onBeforeExit: database.close,
  );

  runApp(
    ProviderScope(
      overrides: [
        desktopLifecycleServiceProvider.overrideWithValue(lifecycleService),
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
