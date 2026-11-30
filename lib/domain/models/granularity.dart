import '../../core/utils/period_key_utils.dart';

/// Four planning time scales ordered strictly from finest to coarsest.
///
/// DB integer values are fixed by schema contract (`1..4`) and immutable on a
/// task after creation.
enum Granularity {
  day(1, '日'),
  week(2, '周'),
  month(3, '月'),
  year(4, '年');

  const Granularity(this.dbValue, this.label);

  final int dbValue;
  final String label;

  static Granularity fromDbValue(int value) {
    return switch (value) {
      1 => Granularity.day,
      2 => Granularity.week,
      3 => Granularity.month,
      4 => Granularity.year,
      _ => throw ArgumentError.value(
          value,
          'value',
          'Unknown granularity DB value (expected 1..4).',
        ),
    };
  }

  static Granularity? tryFromDbValue(int value) {
    return switch (value) {
      1 => Granularity.day,
      2 => Granularity.week,
      3 => Granularity.month,
      4 => Granularity.year,
      _ => null,
    };
  }

  /// Strict partial order invariant: a parent must be strictly coarser than its
  /// child (`parent.granularity > child.granularity`).
  bool canBeParentOf(Granularity child) => dbValue > child.dbValue;

  String periodKeyForDate(DateTime localDate) {
    return switch (this) {
      Granularity.day => PeriodKeyUtils.formatDayKey(localDate),
      Granularity.week => PeriodKeyUtils.formatIsoWeekKey(localDate),
      Granularity.month => PeriodKeyUtils.formatMonthKey(localDate),
      Granularity.year => PeriodKeyUtils.formatYearKey(localDate),
    };
  }

  bool isValidPeriodKey(String key) {
    return switch (this) {
      Granularity.day => PeriodKeyUtils.isValidDayKey(key),
      Granularity.week => PeriodKeyUtils.isValidIsoWeekKey(key),
      Granularity.month => PeriodKeyUtils.isValidMonthKey(key),
      Granularity.year => PeriodKeyUtils.isValidYearKey(key),
    };
  }

  LocalDateRange? tryParsePeriodRange(String key) {
    return switch (this) {
      Granularity.day => _tryDayRange(key),
      Granularity.week => PeriodKeyUtils.tryParseIsoWeekRange(key),
      Granularity.month => PeriodKeyUtils.tryParseMonthRange(key),
      Granularity.year => PeriodKeyUtils.tryParseYearRange(key),
    };
  }

  String shiftPeriodKey(String key, int delta) {
    return switch (this) {
      Granularity.day => PeriodKeyUtils.shiftDayKey(key, delta),
      Granularity.week => PeriodKeyUtils.shiftIsoWeekKey(key, delta),
      Granularity.month => PeriodKeyUtils.shiftMonthKey(key, delta),
      Granularity.year => PeriodKeyUtils.shiftYearKey(key, delta),
    };
  }

  /// Compares two validated keys of this granularity chronologically.
  /// Throws [FormatException] if either key is invalid for this granularity.
  int comparePeriodKeys(String a, String b) {
    if (!isValidPeriodKey(a)) {
      throw FormatException('Invalid $name period_key: "$a"');
    }
    if (!isValidPeriodKey(b)) {
      throw FormatException('Invalid $name period_key: "$b"');
    }
    return a.compareTo(b);
  }

  static LocalDateRange? _tryDayRange(String key) {
    final DateTime? date = PeriodKeyUtils.tryParseDayKey(key);
    if (date == null) {
      return null;
    }
    return LocalDateRange(start: date, end: date);
  }
}
