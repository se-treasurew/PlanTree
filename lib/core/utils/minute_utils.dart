import 'period_key_utils.dart';

/// Pure-Dart schedule minute and reminder trigger helpers.
///
/// Start minute range: `0..1439` (`00:00..23:59`).
/// End minute range:   `1..1440` (`00:01..24:00`), strictly `end > start`.
abstract final class MinuteUtils {
  static const int minStartMinute = 0;
  static const int maxStartMinute = 1439;
  static const int minEndMinute = 1;
  static const int maxEndMinute = 1440;
  static const int defaultTimelineDurationMinutes = 30;
  static const int minTimelineSlotMinutes = 15;
  static final RegExp _timeInputPattern = RegExp(r'^([0-9]{1,2}):?([0-9]{2})$');

  /// Accepts `H:mm`, `HH:mm`, and their compact numeric forms.
  static int? tryParseTimeInput(String input, {bool isEnd = false}) {
    final RegExpMatch? match = _timeInputPattern.firstMatch(input.trim());
    if (match == null) return null;
    final int hour = int.parse(match.group(1)!);
    final int minute = int.parse(match.group(2)!);
    if (isEnd && hour == 24 && minute == 0) return maxEndMinute;
    if (hour > 23 || minute > 59 || (isEnd && hour == 0 && minute == 0)) {
      return null;
    }
    return hour * 60 + minute;
  }

  /// Returns `null` when valid, or a human-readable validation error message.
  static String? validateSchedule({
    required bool isDayTask,
    required int? startMinute,
    required int? endMinute,
    required int? remindOffsetMinutes,
  }) {
    final bool hasStart = startMinute != null;
    final bool hasEnd = endMinute != null;
    if (hasStart != hasEnd) {
      return '排期的开始分钟与结束分钟必须同时为空或同时有值。';
    }

    if (!hasStart) {
      if (remindOffsetMinutes != null) {
        return '仅已排期的日任务允许设置提醒提前量。';
      }
      return null;
    }

    if (!isDayTask) {
      return '仅日任务允许设置时间排期。';
    }

    if (startMinute < minStartMinute || startMinute > maxStartMinute) {
      return '开始分钟必须在 $minStartMinute..$maxStartMinute 之间。';
    }
    if (endMinute! < minEndMinute || endMinute > maxEndMinute) {
      return '结束分钟必须在 $minEndMinute..$maxEndMinute 之间。';
    }
    if (endMinute <= startMinute) {
      return '结束分钟必须严格晚于开始分钟。';
    }
    if (remindOffsetMinutes != null && remindOffsetMinutes < 0) {
      return '提醒提前分钟数不能为负数。';
    }
    return null;
  }

  /// Formats an integer minute-of-day (`0..1440`) as `"HH:mm"`.
  /// `1440` renders as `"24:00"`.
  static String formatMinuteOfDay(int minute) {
    if (minute < minStartMinute || minute > maxEndMinute) {
      throw RangeError.range(minute, minStartMinute, maxEndMinute, 'minute');
    }
    if (minute == maxEndMinute) {
      return '24:00';
    }
    final int hours = minute ~/ 60;
    final int mins = minute % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${mins.toString().padLeft(2, '0')}';
  }

  /// Computes the local [DateTime] when a scheduled day task starts.
  static DateTime localTaskStart(String dayPeriodKey, int startMinute) {
    final DateTime? date = PeriodKeyUtils.tryParseDayKey(dayPeriodKey);
    if (date == null) {
      throw FormatException('Invalid DAY period_key: "$dayPeriodKey"');
    }
    if (startMinute < minStartMinute || startMinute > maxStartMinute) {
      throw RangeError.range(
        startMinute,
        minStartMinute,
        maxStartMinute,
        'startMinute',
      );
    }
    return DateTime(
      date.year,
      date.month,
      date.day,
      startMinute ~/ 60,
      startMinute % 60,
    );
  }

  /// Computes the local [DateTime] when a scheduled day task ends.
  /// `endMinute == 1440` resolves to `00:00` of the following local calendar day.
  static DateTime localTaskEnd(String dayPeriodKey, int endMinute) {
    final DateTime? date = PeriodKeyUtils.tryParseDayKey(dayPeriodKey);
    if (date == null) {
      throw FormatException('Invalid DAY period_key: "$dayPeriodKey"');
    }
    if (endMinute < minEndMinute || endMinute > maxEndMinute) {
      throw RangeError.range(
        endMinute,
        minEndMinute,
        maxEndMinute,
        'endMinute',
      );
    }
    if (endMinute == maxEndMinute) {
      final DateTime nextDayUtc = DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).add(const Duration(days: 1));
      return DateTime(nextDayUtc.year, nextDayUtc.month, nextDayUtc.day);
    }
    return DateTime(
      date.year,
      date.month,
      date.day,
      endMinute ~/ 60,
      endMinute % 60,
    );
  }

  /// Computes the local reminder trigger instant:
  /// `(local task date + startMinute) - remindOffsetMinutes`.
  /// Naturally supports cross-midnight reminders (e.g. `00:10 - 30m` -> prev day `23:40`).
  static DateTime computeReminderTriggerLocal({
    required String dayPeriodKey,
    required int startMinute,
    required int remindOffsetMinutes,
  }) {
    if (remindOffsetMinutes < 0) {
      throw RangeError.value(
        remindOffsetMinutes,
        'remindOffsetMinutes',
        'Must be non-negative',
      );
    }
    final DateTime start = localTaskStart(dayPeriodKey, startMinute);
    return start.subtract(Duration(minutes: remindOffsetMinutes));
  }
}
