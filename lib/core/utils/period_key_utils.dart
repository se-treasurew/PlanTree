/// Inclusive calendar date range represented by local date-only [DateTime]
/// values (time component is `00:00:00`).
class LocalDateRange {
  const LocalDateRange({
    required this.start,
    required this.end,
  });

  final DateTime start;
  final DateTime end;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is LocalDateRange && start == other.start && end == other.end);
  }

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'LocalDateRange(start: $start, end: $end)';
}

/// Pure-Dart calendar & ISO-8601 week period key utilities.
///
/// Canonical formats (computed against the local calendar):
/// - DAY:   `YYYY-MM-DD`
/// - WEEK:  `YYYY-Www` (Monday start, ISO week-numbering year)
/// - MONTH: `YYYY-MM`
/// - YEAR:  `YYYY`
abstract final class PeriodKeyUtils {
  static final RegExp _dayRegex = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _weekRegex = RegExp(r'^(\d{4})-W(\d{2})$');
  static final RegExp _monthRegex = RegExp(r'^(\d{4})-(\d{2})$');
  static final RegExp _yearRegex = RegExp(r'^(\d{4})$');

  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String formatDayKey(DateTime localDate) {
    final String y = localDate.year.toString().padLeft(4, '0');
    final String m = localDate.month.toString().padLeft(2, '0');
    final String d = localDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatMonthKey(DateTime localDate) {
    final String y = localDate.year.toString().padLeft(4, '0');
    final String m = localDate.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static String formatYearKey(DateTime localDate) {
    return localDate.year.toString().padLeft(4, '0');
  }

  /// Computes the ISO-8601 week key (`YYYY-Www`, Monday start) for [localDate].
  static String formatIsoWeekKey(DateTime localDate) {
    final ({int isoYear, int isoWeek}) parts = isoWeekParts(localDate);
    final String y = parts.isoYear.toString().padLeft(4, '0');
    final String w = parts.isoWeek.toString().padLeft(2, '0');
    return '$y-W$w';
  }

  /// Returns the ISO-8601 week-numbering year and week number (`1..53`)
  /// using UTC date arithmetic so local DST transitions cannot shift days.
  static ({int isoYear, int isoWeek}) isoWeekParts(DateTime localDate) {
    final DateTime utcDate = DateTime.utc(
      localDate.year,
      localDate.month,
      localDate.day,
    );
    final DateTime thursday = utcDate.add(
      Duration(days: DateTime.thursday - utcDate.weekday),
    );
    final int isoYear = thursday.year;
    final DateTime jan1 = DateTime.utc(isoYear, 1, 1);
    final int dayOfYear = thursday.difference(jan1).inDays;
    final int isoWeek = (dayOfYear ~/ 7) + 1;
    return (isoYear: isoYear, isoWeek: isoWeek);
  }

  /// Returns the number of ISO-8601 weeks (`52` or `53`) in [isoYear].
  ///
  /// By ISO-8601 definition, December 28 always falls in the final ISO week
  /// of its own week-numbering year.
  static int isoWeeksInYear(int isoYear) {
    return isoWeekParts(DateTime.utc(isoYear, 12, 28)).isoWeek;
  }

  static bool isValidDayKey(String key) => tryParseDayKey(key) != null;

  static bool isValidIsoWeekKey(String key) => tryParseIsoWeekRange(key) != null;

  static bool isValidMonthKey(String key) => tryParseMonthRange(key) != null;

  static bool isValidYearKey(String key) => tryParseYearRange(key) != null;

  static DateTime? tryParseDayKey(String key) {
    final RegExpMatch? match = _dayRegex.firstMatch(key);
    if (match == null) {
      return null;
    }
    final int year = int.parse(match.group(1)!);
    final int month = int.parse(match.group(2)!);
    final int day = int.parse(match.group(3)!);
    if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final DateTime utcCheck = DateTime.utc(year, month, day);
    if (utcCheck.year != year ||
        utcCheck.month != month ||
        utcCheck.day != day) {
      return null;
    }
    return DateTime(year, month, day);
  }

  static LocalDateRange? tryParseIsoWeekRange(String key) {
    final RegExpMatch? match = _weekRegex.firstMatch(key);
    if (match == null) {
      return null;
    }
    final int isoYear = int.parse(match.group(1)!);
    final int isoWeek = int.parse(match.group(2)!);
    if (isoYear < 1 || isoWeek < 1) {
      return null;
    }
    final int maxWeeks = isoWeeksInYear(isoYear);
    if (isoWeek > maxWeeks) {
      return null;
    }

    final DateTime jan4 = DateTime.utc(isoYear, 1, 4);
    final DateTime week1Monday = jan4.subtract(
      Duration(days: jan4.weekday - DateTime.monday),
    );
    final DateTime mondayUtc = week1Monday.add(
      Duration(days: (isoWeek - 1) * 7),
    );
    final DateTime sundayUtc = mondayUtc.add(const Duration(days: 6));

    return LocalDateRange(
      start: DateTime(mondayUtc.year, mondayUtc.month, mondayUtc.day),
      end: DateTime(sundayUtc.year, sundayUtc.month, sundayUtc.day),
    );
  }

  static LocalDateRange? tryParseMonthRange(String key) {
    final RegExpMatch? match = _monthRegex.firstMatch(key);
    if (match == null) {
      return null;
    }
    final int year = int.parse(match.group(1)!);
    final int month = int.parse(match.group(2)!);
    if (year < 1 || month < 1 || month > 12) {
      return null;
    }
    final DateTime start = DateTime(year, month, 1);
    final DateTime lastDayUtc = DateTime.utc(year, month + 1, 0);
    final DateTime end = DateTime(
      lastDayUtc.year,
      lastDayUtc.month,
      lastDayUtc.day,
    );
    return LocalDateRange(start: start, end: end);
  }

  static LocalDateRange? tryParseYearRange(String key) {
    final RegExpMatch? match = _yearRegex.firstMatch(key);
    if (match == null) {
      return null;
    }
    final int year = int.parse(match.group(1)!);
    if (year < 1) {
      return null;
    }
    return LocalDateRange(
      start: DateTime(year, 1, 1),
      end: DateTime(year, 12, 31),
    );
  }

  static String shiftDayKey(String dayKey, int deltaDays) {
    final DateTime? parsed = tryParseDayKey(dayKey);
    if (parsed == null) {
      throw FormatException('Invalid DAY period_key: "$dayKey"');
    }
    final DateTime shiftedUtc = DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
    ).add(Duration(days: deltaDays));
    return formatDayKey(
      DateTime(shiftedUtc.year, shiftedUtc.month, shiftedUtc.day),
    );
  }

  static String shiftIsoWeekKey(String weekKey, int deltaWeeks) {
    final LocalDateRange? range = tryParseIsoWeekRange(weekKey);
    if (range == null) {
      throw FormatException('Invalid WEEK period_key: "$weekKey"');
    }
    final DateTime shiftedUtc = DateTime.utc(
      range.start.year,
      range.start.month,
      range.start.day,
    ).add(Duration(days: deltaWeeks * 7));
    return formatIsoWeekKey(
      DateTime(shiftedUtc.year, shiftedUtc.month, shiftedUtc.day),
    );
  }

  static String shiftMonthKey(String monthKey, int deltaMonths) {
    final LocalDateRange? range = tryParseMonthRange(monthKey);
    if (range == null) {
      throw FormatException('Invalid MONTH period_key: "$monthKey"');
    }
    final int totalMonths =
        (range.start.year * 12) + (range.start.month - 1) + deltaMonths;
    final int targetYear = totalMonths ~/ 12;
    final int targetMonth = (totalMonths % 12) + 1;
    if (targetYear < 1 || targetYear > 9999) {
      throw RangeError('Shifted month out of supported year bounds: $targetYear');
    }
    return formatMonthKey(DateTime(targetYear, targetMonth, 1));
  }

  static String shiftYearKey(String yearKey, int deltaYears) {
    final LocalDateRange? range = tryParseYearRange(yearKey);
    if (range == null) {
      throw FormatException('Invalid YEAR period_key: "$yearKey"');
    }
    final int targetYear = range.start.year + deltaYears;
    if (targetYear < 1 || targetYear > 9999) {
      throw RangeError('Shifted year out of supported year bounds: $targetYear');
    }
    return formatYearKey(DateTime(targetYear, 1, 1));
  }

  /// Returns true when the calendar period represented by [range] ended
  /// strictly before [localNow]'s local calendar day.
  static bool isRangeEnded(LocalDateRange range, DateTime localNow) {
    final DateTime today = dateOnly(localNow);
    return range.end.isBefore(today);
  }

  /// Calendar day difference `(later - earlier)` in whole days using UTC math.
  static int wholeDaysBetween(DateTime earlier, DateTime later) {
    final DateTime a = DateTime.utc(earlier.year, earlier.month, earlier.day);
    final DateTime b = DateTime.utc(later.year, later.month, later.day);
    return b.difference(a).inDays;
  }
}
