import 'package:drift/drift.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/granularity.dart';
import '../../domain/repositories/settings_repository.dart';
import '../local/app_database.dart';

/// Drift/SQLite implementation of [SettingsRepository].
class LocalSettingsRepository implements SettingsRepository {
  const LocalSettingsRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<AppSettings> watchSettings() {
    return _db
        .select(_db.appSettingsEntries)
        .watch()
        .map(_mapRowsToSettings);
  }

  @override
  Future<AppSettings> getSettings() async {
    final List<AppSettingRow> rows =
        await _db.select(_db.appSettingsEntries).get();
    return _mapRowsToSettings(rows);
  }

  @override
  Future<AppSettings> setViewEnabled(
    Granularity granularity,
    bool enabled,
  ) {
    return _db.transaction(() async {
      final AppSettings current = await getSettings();
      if (!enabled && !current.canDisableView(granularity)) {
        throw const LastVisibleViewException();
      }
      final String key = AppSettings.settingKeyForGranularity(granularity);
      await _upsertBool(key, enabled);
      return getSettings();
    });
  }

  @override
  Future<AppSettings> setDayTimelineEnabled(bool enabled) {
    return _db.transaction(() async {
      await _upsertBool(AppSettings.keyDayTimelineEnabled, enabled);
      return getSettings();
    });
  }

  @override
  Future<AppSettings> setTimelineZoomPanEnabled(bool enabled) {
    return _db.transaction(() async {
      await _upsertBool(AppSettings.keyTimelineZoomPanEnabled, enabled);
      return getSettings();
    });
  }

  @override
  Future<AppSettings> setLaunchAtStartupEnabled(bool enabled) {
    return _db.transaction(() async {
      await _upsertBool(AppSettings.keyLaunchAtStartupEnabled, enabled);
      return getSettings();
    });
  }

  @override
  Future<AppSettings> setWindowCloseBehavior(WindowCloseBehavior behavior) {
    return _db.transaction(() async {
      await _upsertBool(
        AppSettings.keyAskBeforeClose,
        behavior == WindowCloseBehavior.ask,
      );
      await _upsertBool(
        AppSettings.keyCloseToTray,
        behavior == WindowCloseBehavior.hideToTray,
      );
      return getSettings();
    });
  }

  @override
  Future<AppSettings> setDesktopNoteEnabled(bool enabled) {
    return _db.transaction(() async {
      await _upsertBool(AppSettings.keyDesktopNoteEnabled, enabled);
      return getSettings();
    });
  }

  @override
  Future<AppSettings> setDesktopNoteAlwaysOnTop(bool alwaysOnTop) {
    return _db.transaction(() async {
      await _upsertBool(AppSettings.keyDesktopNoteAlwaysOnTop, alwaysOnTop);
      return getSettings();
    });
  }

  @override
  Future<AppSettings> setDesktopNoteLocked(bool locked) {
    return _db.transaction(() async {
      await _upsertBool(AppSettings.keyDesktopNoteLocked, locked);
      return getSettings();
    });
  }

  Future<void> _upsertBool(String key, bool value) {
    return _db.into(_db.appSettingsEntries).insert(
          AppSettingsEntriesCompanion.insert(
            key: key,
            value: value ? 1 : 0,
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  AppSettings _mapRowsToSettings(List<AppSettingRow> rows) {
    final Map<String, bool> map = <String, bool>{
      for (final AppSettingRow row in rows) row.key: row.value == 1,
    };

    final WindowCloseBehavior closeBehavior = switch ((
      map[AppSettings.keyAskBeforeClose],
      map[AppSettings.keyCloseToTray],
    )) {
      (false, true) => WindowCloseBehavior.hideToTray,
      (false, false) => WindowCloseBehavior.exit,
      _ => AppSettings.defaults.windowCloseBehavior,
    };

    return AppSettings(
      dayViewEnabled: map[AppSettings.keyDayViewEnabled] ??
          AppSettings.defaults.dayViewEnabled,
      weekViewEnabled: map[AppSettings.keyWeekViewEnabled] ??
          AppSettings.defaults.weekViewEnabled,
      monthViewEnabled: map[AppSettings.keyMonthViewEnabled] ??
          AppSettings.defaults.monthViewEnabled,
      yearViewEnabled: map[AppSettings.keyYearViewEnabled] ??
          AppSettings.defaults.yearViewEnabled,
      dayTimelineEnabled: map[AppSettings.keyDayTimelineEnabled] ??
          AppSettings.defaults.dayTimelineEnabled,
      timelineZoomPanEnabled: map[AppSettings.keyTimelineZoomPanEnabled] ??
          AppSettings.defaults.timelineZoomPanEnabled,
      launchAtStartupEnabled: map[AppSettings.keyLaunchAtStartupEnabled] ??
          AppSettings.defaults.launchAtStartupEnabled,
      windowCloseBehavior: closeBehavior,
      desktopNoteEnabled: map[AppSettings.keyDesktopNoteEnabled] ??
          AppSettings.defaults.desktopNoteEnabled,
      desktopNoteAlwaysOnTop: map[AppSettings.keyDesktopNoteAlwaysOnTop] ??
          AppSettings.defaults.desktopNoteAlwaysOnTop,
      desktopNoteLocked: map[AppSettings.keyDesktopNoteLocked] ??
          AppSettings.defaults.desktopNoteLocked,
    );
  }
}
