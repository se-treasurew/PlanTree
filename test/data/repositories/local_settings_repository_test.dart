import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';

void main() {
  group('LocalSettingsRepository', () {
    late AppDatabase db;
    late LocalSettingsRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = LocalSettingsRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('returns defaults when app_settings table is empty', () async {
      final AppSettings settings = await repo.getSettings();
      expect(settings, AppSettings.defaults);
      expect(settings.dayViewEnabled, isTrue);
      expect(settings.weekViewEnabled, isTrue);
      expect(settings.monthViewEnabled, isTrue);
      expect(settings.yearViewEnabled, isTrue);
      expect(settings.dayTimelineEnabled, isTrue);
      expect(settings.timelineZoomPanEnabled, isTrue);
      expect(settings.timelineDragLockThresholdPercent, 40);
      expect(settings.launchAtStartupEnabled, isFalse);
      expect(settings.windowCloseBehavior, WindowCloseBehavior.ask);
      expect(settings.defaultStartupGranularity, Granularity.day);
    });

    test('persists independent switches and updates startup fallback chain', () async {
      AppSettings s = await repo.setViewEnabled(Granularity.day, false);
      expect(s.dayViewEnabled, isFalse);
      expect(s.defaultStartupGranularity, Granularity.week);

      s = await repo.setViewEnabled(Granularity.week, false);
      expect(s.defaultStartupGranularity, Granularity.month);

      s = await repo.setViewEnabled(Granularity.month, false);
      expect(s.defaultStartupGranularity, Granularity.year);
      expect(s.enabledViewCount, 1);
      expect(s.canDisableView(Granularity.year), isFalse);

      // Must reject disabling the final enabled time-scale view!
      await expectLater(
        repo.setViewEnabled(Granularity.year, false),
        throwsA(isA<LastVisibleViewException>()),
      );

      final AppSettings afterRejected = await repo.getSettings();
      expect(afterRejected.yearViewEnabled, isTrue);
      expect(afterRejected.enabledViewCount, 1);

      // Re-enabling day restores default startup to Day
      final AppSettings reEnabled =
          await repo.setViewEnabled(Granularity.day, true);
      expect(reEnabled.defaultStartupGranularity, Granularity.day);
      expect(reEnabled.enabledViewCount, 2);
    });

    test('persists timeline and launch-at-startup toggles independently', () async {
      await repo.setDayTimelineEnabled(false);
      await repo.setTimelineZoomPanEnabled(false);
      await repo.setTimelineDragLockThresholdPercent(65);
      await repo.setLaunchAtStartupEnabled(true);

      final AppSettings loaded = await repo.getSettings();
      expect(loaded.dayTimelineEnabled, isFalse);
      expect(loaded.timelineZoomPanEnabled, isFalse);
      expect(loaded.timelineDragLockThresholdPercent, 65);
      expect(loaded.launchAtStartupEnabled, isTrue);

      await repo.setTimelineDragLockThresholdPercent(0);
      expect((await repo.getSettings()).timelineDragLockThresholdPercent, 0);
      await repo.setTimelineDragLockThresholdPercent(100);
      expect((await repo.getSettings()).timelineDragLockThresholdPercent, 100);

      await expectLater(
        repo.setTimelineDragLockThresholdPercent(-1),
        throwsA(isA<DomainValidationException>()),
      );
      await expectLater(
        repo.setTimelineDragLockThresholdPercent(101),
        throwsA(isA<DomainValidationException>()),
      );
    });

    test('resolveDrillDownGranularity follows Year -> Month -> Week -> Day fallback chain',
        () {
      expect(
        AppSettings.defaults.resolveDrillDownGranularity(Granularity.year),
        Granularity.month,
      );
      expect(
        AppSettings.defaults.resolveDrillDownGranularity(Granularity.month),
        Granularity.week,
      );
      expect(
        AppSettings.defaults.resolveDrillDownGranularity(Granularity.week),
        Granularity.day,
      );
      expect(
        AppSettings.defaults.resolveDrillDownGranularity(Granularity.day),
        isNull,
      );

      // Month disabled -> Year drills straight to Week
      const AppSettings noMonth = AppSettings(monthViewEnabled: false);
      expect(
        noMonth.resolveDrillDownGranularity(Granularity.year),
        Granularity.week,
      );

      // Week disabled -> Month skips directly to Day
      const AppSettings noWeek = AppSettings(weekViewEnabled: false);
      expect(
        noWeek.resolveDrillDownGranularity(Granularity.month),
        Granularity.day,
      );

      // Month & Week disabled -> Year skips directly to Day
      const AppSettings onlyYearAndDay = AppSettings(
        monthViewEnabled: false,
        weekViewEnabled: false,
      );
      expect(
        onlyYearAndDay.resolveDrillDownGranularity(Granularity.year),
        Granularity.day,
      );

      // Only Year enabled -> null (opens PeriodDetailDialog)
      const AppSettings onlyYear = AppSettings(
        monthViewEnabled: false,
        weekViewEnabled: false,
        dayViewEnabled: false,
      );
      expect(
        onlyYear.resolveDrillDownGranularity(Granularity.year),
        isNull,
      );

      // Week & Day disabled -> Month returns null (opens PeriodDetailDialog)
      const AppSettings noWeekOrDay = AppSettings(
        weekViewEnabled: false,
        dayViewEnabled: false,
      );
      expect(
        noWeekOrDay.resolveDrillDownGranularity(Granularity.month),
        isNull,
      );
    });
  });

  test('keeps each close choice after reopening the same settings database',
      () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'plantree_close_settings_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File file = File('${directory.path}${Platform.pathSeparator}app.db');

    Future<T> withRepo<T>(
      Future<T> Function(LocalSettingsRepository settings) action,
    ) async {
      final AppDatabase onDisk = AppDatabase(NativeDatabase(file));
      try {
        return await action(LocalSettingsRepository(onDisk));
      } finally {
        await onDisk.close();
      }
    }

    await withRepo((LocalSettingsRepository settings) async {
      await settings.setViewEnabled(Granularity.day, false);
      expect(
        (await settings.getSettings()).windowCloseBehavior,
        WindowCloseBehavior.ask,
      );
    });

    for (final WindowCloseBehavior behavior in <WindowCloseBehavior>[
      WindowCloseBehavior.hideToTray,
      WindowCloseBehavior.exit,
      WindowCloseBehavior.ask,
    ]) {
      await withRepo((LocalSettingsRepository settings) async {
        final AppSettings saved = await settings.setWindowCloseBehavior(
          behavior,
        );
        expect(saved.windowCloseBehavior, behavior);
      });
      final AppSettings reopened = await withRepo(
        (LocalSettingsRepository settings) => settings.getSettings(),
      );
      expect(reopened.windowCloseBehavior, behavior);
      expect(reopened.dayViewEnabled, isFalse);
    }
  });

  test('migrates v1 SQLite database to v2 losslessly and unlocks 0..100 integer settings',
      () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'plantree_migrate_v1_v2_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final File file = File('${directory.path}${Platform.pathSeparator}v1.db');

    // Seed a real schema v1 database (app_settings with CHECK (value IN (0, 1)))
    // before Drift runs its v1 -> v2 upgrade migration.
    final AppDatabase upgraded = AppDatabase(
      NativeDatabase(
        file,
        setup: (rawDb) {
          final int userVersion =
              rawDb.select('PRAGMA user_version').first.values.first! as int;
          if (userVersion != 0) {
            return;
          }
          rawDb.execute('PRAGMA foreign_keys = ON');
          rawDb.execute('''
            CREATE TABLE tasks (
              id TEXT NOT NULL PRIMARY KEY,
              title TEXT NOT NULL,
              note TEXT NULL,
              parent_id TEXT NULL REFERENCES tasks (id),
              granularity INTEGER NOT NULL,
              period_key TEXT NOT NULL,
              original_period_key TEXT NOT NULL,
              defer_count INTEGER NOT NULL DEFAULT 0,
              start_minute INTEGER NULL,
              end_minute INTEGER NULL,
              remind_offset_minutes INTEGER NULL,
              notified_at INTEGER NULL,
              status INTEGER NOT NULL DEFAULT 0,
              sort_order REAL NOT NULL DEFAULT 0.0,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              completed_at INTEGER NULL,
              deleted_at INTEGER NULL
            )
          ''');
          rawDb.execute('''
            CREATE TABLE app_settings (
              key TEXT NOT NULL PRIMARY KEY,
              value INTEGER NOT NULL,
              CHECK (value IN (0, 1))
            )
          ''');
          rawDb.execute(
            'INSERT INTO tasks (id, title, granularity, period_key, original_period_key, created_at, updated_at) '
            "VALUES ('yr-1', '2026 年度目标', 4, '2026', '2026', 1000, 1000)",
          );
          rawDb.execute(
            'INSERT INTO tasks (id, title, parent_id, granularity, period_key, original_period_key, start_minute, end_minute, created_at, updated_at) '
            "VALUES ('dy-1', '旧库关联日任务', 'yr-1', 1, '2026-12-01', '2026-12-01', 540, 600, 2000, 2000)",
          );
          rawDb.execute(
            'INSERT INTO app_settings (key, value) VALUES '
            "('week_view_enabled', 0), "
            "('ask_before_close', 0), "
            "('close_to_tray', 1)",
          );
          rawDb.execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(upgraded.close);

    final LocalSettingsRepository settingsRepo =
        LocalSettingsRepository(upgraded);
    final LocalTaskRepository taskRepo = LocalTaskRepository(upgraded);

    // 1. Existing v1 boolean settings and tasks + FK relations remain intact.
    final AppSettings afterUpgrade = await settingsRepo.getSettings();
    expect(afterUpgrade.weekViewEnabled, isFalse);
    expect(afterUpgrade.windowCloseBehavior, WindowCloseBehavior.hideToTray);
    expect(afterUpgrade.timelineDragLockThresholdPercent, 40);

    final List<TaskItem> tasks = await taskRepo.getAllLive();
    expect(tasks, hasLength(2));
    final TaskItem dayTask = tasks.firstWhere((TaskItem t) => t.id == 'dy-1');
    expect(dayTask.parentId, 'yr-1');
    expect(dayTask.startMinute, 540);
    expect(dayTask.endMinute, 600);

    // 2. Writing 0..100 integer threshold succeeds on the upgraded v2 table.
    final AppSettings saved =
        await settingsRepo.setTimelineDragLockThresholdPercent(75);
    expect(saved.timelineDragLockThresholdPercent, 75);
    expect(saved.weekViewEnabled, isFalse);
  });
}
