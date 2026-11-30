import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/task_lifecycle_service.dart';
import '../../domain/services/task_relation_service.dart';
import '../../domain/services/timeline_layout_service.dart';

/// Abstract [TaskRepository] injected from `main.dart` (Composition Root).
final taskRepositoryProvider = Provider<TaskRepository>(
  (Ref ref) => throw UnimplementedError(
    'taskRepositoryProvider must be overridden at ProviderScope.',
  ),
);

/// Abstract [SettingsRepository] injected from `main.dart` (Composition Root).
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (Ref ref) => throw UnimplementedError(
    'settingsRepositoryProvider must be overridden at ProviderScope.',
  ),
);

/// Injectable local clock for deterministic tests and day rollover logic.
final localClockProvider = Provider<DateTime Function()>(
  (Ref ref) => DateTime.now,
);

final taskRelationServiceProvider = Provider<TaskRelationService>(
  (Ref ref) => const TaskRelationService(),
);

final taskLifecycleServiceProvider = Provider<TaskLifecycleService>(
  (Ref ref) => const TaskLifecycleService(),
);

final timelineLayoutServiceProvider = Provider<TimelineLayoutService>(
  (Ref ref) => const TimelineLayoutService(),
);

final appSettingsStreamProvider = StreamProvider<AppSettings>((Ref ref) {
  return ref.watch(settingsRepositoryProvider).watchSettings();
});
