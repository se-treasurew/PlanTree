import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/desktop_lifecycle_service.dart';
import '../../core/platform/noop_desktop_lifecycle_service.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';

/// Top-level workspace sections hosted by the main desktop shell.
enum AppSection {
  day('日视图', '日'),
  week('周视图', '周'),
  month('月视图', '月'),
  year('年视图', '年'),
  treeReview('目标树总览', '目标树'),
  settings('设置', '设置');

  const AppSection(this.title, this.shortLabel);

  final String title;
  final String shortLabel;

  Granularity? get granularity {
    return switch (this) {
      AppSection.day => Granularity.day,
      AppSection.week => Granularity.week,
      AppSection.month => Granularity.month,
      AppSection.year => Granularity.year,
      AppSection.treeReview || AppSection.settings => null,
    };
  }

  static AppSection fromGranularity(Granularity granularity) {
    return switch (granularity) {
      Granularity.day => AppSection.day,
      Granularity.week => AppSection.week,
      Granularity.month => AppSection.month,
      Granularity.year => AppSection.year,
    };
  }

  /// Resolves [raw] against current [settings]: if [raw] is a disabled
  /// time-scale view, falls back to the finest enabled granularity
  /// (`DAY -> WEEK -> MONTH -> YEAR`).
  static AppSection resolveForSettings(AppSection raw, AppSettings settings) {
    final Granularity? g = raw.granularity;
    if (g == null || settings.isGranularityVisible(g)) {
      return raw;
    }
    return fromGranularity(settings.defaultStartupGranularity);
  }
}

class ShellNavigationNotifier extends Notifier<AppSection> {
  @override
  AppSection build() => AppSection.day;

  void select(AppSection section) {
    if (state == section) {
      return;
    }
    state = section;
  }
}

final shellNavigationProvider =
    NotifierProvider<ShellNavigationNotifier, AppSection>(
  ShellNavigationNotifier.new,
);

/// Records the latest window-scoped shortcut action for Slice 1 verification
/// and future shell-level intent routing.
class LastShortcutActionNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void record(String actionLabel) {
    state = actionLabel;
  }

  void clear() {
    state = null;
  }
}

final lastShortcutActionProvider =
    NotifierProvider<LastShortcutActionNotifier, String?>(
  LastShortcutActionNotifier.new,
);

/// Desktop lifecycle service injected from `main.dart` (Composition Root).
/// Defaults to a safe no-op implementation for tests and non-desktop targets.
final desktopLifecycleServiceProvider = Provider<DesktopLifecycleService>(
  (Ref ref) => NoopDesktopLifecycleService(),
);
