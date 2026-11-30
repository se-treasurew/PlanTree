import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/platform/desktop_lifecycle_service.dart';
import 'core/platform/noop_desktop_lifecycle_service.dart';
import 'core/platform/windows_desktop_lifecycle_service.dart';
import 'presentation/providers/shell_navigation_provider.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  final bool startMinimized = DesktopStartupPolicy.hasMinimizedArg(args);
  final DesktopLifecycleService lifecycleService = _createLifecycleService();

  await lifecycleService.initialize(startMinimized: startMinimized);

  runApp(
    ProviderScope(
      overrides: [
        desktopLifecycleServiceProvider.overrideWithValue(lifecycleService),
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
