import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/utils/minute_utils.dart';
import 'package:plantree/core/utils/period_key_utils.dart';
import 'package:plantree/domain/models/granularity.dart';

void main() {
  group('PeriodKeyUtils & Granularity period_key', () {
    test('handles cross-year ISO-8601 weeks accurately', () {
      // 2025-12-29 (Mon) belongs to ISO week 2026-W01
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2025, 12, 29)),
        '2026-W01',
      );
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2025, 12, 28)),
        '2025-W52',
      );
      // 2026 starts on Thursday -> 53 ISO weeks
      expect(PeriodKeyUtils.isoWeeksInYear(2025), 52);
      expect(PeriodKeyUtils.isoWeeksInYear(2026), 53);
      expect(PeriodKeyUtils.isoWeeksInYear(2020), 53);
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2026, 12, 31)),
        '2026-W53',
      );
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2027, 1, 1)),
        '2026-W53',
      );
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2027, 1, 3)),
        '2026-W53',
      );
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2027, 1, 4)),
        '2027-W01',
      );
      // 2021-01-01 (Fri) belongs to 2020-W53
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2021, 1, 1)),
        '2020-W53',
      );
      // PlanTree spec example
      expect(
        PeriodKeyUtils.formatIsoWeekKey(DateTime(2026, 11, 30)),
        '2026-W49',
      );
    });

    test('validates ISO week 52 vs 53 and parses exact Mon-Sun date ranges', () {
      expect(Granularity.week.isValidPeriodKey('2026-W53'), isTrue);
      expect(Granularity.week.isValidPeriodKey('2020-W53'), isTrue);
      expect(Granularity.week.isValidPeriodKey('2025-W53'), isFalse);
      expect(Granularity.week.isValidPeriodKey('2026-W00'), isFalse);
      expect(Granularity.week.isValidPeriodKey('2026-W54'), isFalse);
      expect(Granularity.week.isValidPeriodKey('2026-W1'), isFalse);

      final LocalDateRange? w01 = PeriodKeyUtils.tryParseIsoWeekRange('2026-W01');
      expect(w01, isNotNull);
      expect(w01!.start, DateTime(2025, 12, 29));
      expect(w01.end, DateTime(2026, 1, 4));

      final LocalDateRange? w53 = PeriodKeyUtils.tryParseIsoWeekRange('2026-W53');
      expect(w53, isNotNull);
      expect(w53!.start, DateTime(2026, 12, 28));
      expect(w53.end, DateTime(2027, 1, 3));
    });

    test('strictly validates DAY, MONTH, and YEAR calendar dates', () {
      expect(Granularity.day.isValidPeriodKey('2024-02-29'), isTrue);
      expect(Granularity.day.isValidPeriodKey('2026-02-29'), isFalse);
      expect(Granularity.day.isValidPeriodKey('2026-04-31'), isFalse);
      expect(Granularity.day.isValidPeriodKey('2026-13-01'), isFalse);
      expect(Granularity.day.isValidPeriodKey('2026-1-5'), isFalse);

      expect(Granularity.month.isValidPeriodKey('2026-11'), isTrue);
      expect(Granularity.month.isValidPeriodKey('2026-00'), isFalse);
      expect(Granularity.month.isValidPeriodKey('2026-13'), isFalse);

      expect(Granularity.year.isValidPeriodKey('2026'), isTrue);
      expect(Granularity.year.isValidPeriodKey('26'), isFalse);
      expect(Granularity.year.isValidPeriodKey('0000'), isFalse);

      final LocalDateRange? febLeap =
          PeriodKeyUtils.tryParseMonthRange('2024-02');
      expect(febLeap!.end, DateTime(2024, 2, 29));

      final LocalDateRange? febNonLeap =
          PeriodKeyUtils.tryParseMonthRange('2026-02');
      expect(febNonLeap!.end, DateTime(2026, 2, 28));
    });

    test('shifts period keys across year and week-year boundaries', () {
      expect(Granularity.day.shiftPeriodKey('2026-12-31', 1), '2027-01-01');
      expect(Granularity.day.shiftPeriodKey('2024-03-01', -1), '2024-02-29');
      expect(Granularity.week.shiftPeriodKey('2025-W52', 1), '2026-W01');
      expect(Granularity.week.shiftPeriodKey('2026-W53', 1), '2027-W01');
      expect(Granularity.week.shiftPeriodKey('2027-W01', -1), '2026-W53');
      expect(Granularity.month.shiftPeriodKey('2026-12', 1), '2027-01');
      expect(Granularity.month.shiftPeriodKey('2026-01', -1), '2025-12');
      expect(Granularity.year.shiftPeriodKey('2026', 1), '2027');
    });
  });

  group('MinuteUtils', () {
    test('enforces paired schedule bounds and formats 1440 as 24:00', () {
      expect(
        MinuteUtils.validateSchedule(
          isDayTask: true,
          startMinute: 0,
          endMinute: 1440,
          remindOffsetMinutes: 0,
        ),
        isNull,
      );
      expect(
        MinuteUtils.validateSchedule(
          isDayTask: true,
          startMinute: 600,
          endMinute: null,
          remindOffsetMinutes: null,
        ),
        isNotNull,
      );
      expect(
        MinuteUtils.validateSchedule(
          isDayTask: true,
          startMinute: 600,
          endMinute: 600,
          remindOffsetMinutes: null,
        ),
        isNotNull,
      );
      expect(
        MinuteUtils.validateSchedule(
          isDayTask: false,
          startMinute: 540,
          endMinute: 600,
          remindOffsetMinutes: null,
        ),
        isNotNull,
      );
      expect(
        MinuteUtils.validateSchedule(
          isDayTask: true,
          startMinute: null,
          endMinute: null,
          remindOffsetMinutes: 10,
        ),
        isNotNull,
      );
      expect(
        MinuteUtils.validateSchedule(
          isDayTask: true,
          startMinute: 540,
          endMinute: 600,
          remindOffsetMinutes: -1,
        ),
        isNotNull,
      );

      expect(MinuteUtils.formatMinuteOfDay(0), '00:00');
      expect(MinuteUtils.formatMinuteOfDay(510), '08:30');
      expect(MinuteUtils.formatMinuteOfDay(1439), '23:59');
      expect(MinuteUtils.formatMinuteOfDay(1440), '24:00');
    });

    test('computes cross-midnight early reminder trigger and 24:00 end', () {
      // 00:10 on Dec 1 minus 30 minutes -> Nov 30 at 23:40
      final DateTime trigger = MinuteUtils.computeReminderTriggerLocal(
        dayPeriodKey: '2026-12-01',
        startMinute: 10,
        remindOffsetMinutes: 30,
      );
      expect(trigger, DateTime(2026, 11, 30, 23, 40));

      final DateTime endOfDay = MinuteUtils.localTaskEnd('2026-11-30', 1440);
      expect(endOfDay, DateTime(2026, 12, 1, 0, 0));
    });
  });
}
