import '../models/app_settings.dart';
import '../models/granularity.dart';

/// Abstract persistence contract for application settings.
abstract class SettingsRepository {
  Stream<AppSettings> watchSettings();

  Future<AppSettings> getSettings();

  /// Toggles visibility of a single time-scale view (`DAY`/`WEEK`/`MONTH`/`YEAR`).
  /// Throws [LastVisibleViewException] if disabling the final enabled view.
  Future<AppSettings> setViewEnabled(Granularity granularity, bool enabled);

  Future<AppSettings> setDayTimelineEnabled(bool enabled);

  /// Local to this workspace. This preference is not part of cloud sync.
  Future<AppSettings> setMobileOverdueExpanded(bool expanded);

  Future<AppSettings> setTimelineZoomPanEnabled(bool enabled);

  Future<AppSettings> setTimelineDragLockThresholdPercent(int percent);

  Future<AppSettings> setLaunchAtStartupEnabled(bool enabled);

  Future<AppSettings> setWindowCloseBehavior(WindowCloseBehavior behavior);

  Future<AppSettings> setDesktopNoteEnabled(bool enabled);

  Future<AppSettings> setDesktopNoteAlwaysOnTop(bool alwaysOnTop);

  Future<AppSettings> setDesktopNoteLocked(bool locked);
}
