import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';

void main() {
  late AppDatabase db;
  late LocalSettingsRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LocalSettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('LocalSettingsRepository', () {
    test('returns defaults when app_settings table is empty', () async {
      final AppSettings settings = await repo.getSettings();
      expect(settings, AppSettings.defaults);
      expect(settings.dayViewEnabled, isTrue);
      expect(settings.weekViewEnabled, isTrue);
      expect(settings.monthViewEnabled, isTrue);
      expect(settings.yearViewEnabled, isTrue);
      expect(settings.dayTimelineEnabled, isTrue);
      expect(settings.launchAtStartupEnabled, isFalse);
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
      await repo.setLaunchAtStartupEnabled(true);

      final AppSettings loaded = await repo.getSettings();
      expect(loaded.dayTimelineEnabled, isFalse);
      expect(loaded.launchAtStartupEnabled, isTrue);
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
}
