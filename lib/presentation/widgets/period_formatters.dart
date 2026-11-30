import '../../core/utils/minute_utils.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/granularity.dart';

/// Concise Chinese calendar & period display formatters for desktop UI headers.
abstract final class PeriodFormatters {
  static const List<String> weekdayShortLabels = <String>[
    '一',
    '二',
    '三',
    '四',
    '五',
    '六',
    '日',
  ];

  static String weekdayZh(int weekday) {
    final int index = (weekday - 1).clamp(0, 6);
    return '周${weekdayShortLabels[index]}';
  }

  static String formatDayHeader(DateTime date) {
    final String m = date.month.toString().padLeft(2, '0');
    final String d = date.day.toString().padLeft(2, '0');
    return '${date.year}年$m月$d日 · ${weekdayZh(date.weekday)}';
  }

  static String formatYearMonth(int year, int month) {
    return '$year年${month.toString().padLeft(2, '0')}月';
  }

  static String formatMonthDay(DateTime date) {
    return '${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')}';
  }

  static String formatWeekHeader(DateTime date) {
    final String weekKey = PeriodKeyUtils.formatIsoWeekKey(date);
    final LocalDateRange? range = PeriodKeyUtils.tryParseIsoWeekRange(weekKey);
    if (range == null) {
      return weekKey;
    }
    return '$weekKey · ${formatMonthDay(range.start)}–${formatMonthDay(range.end)}';
  }

  static String formatYearHeader(DateTime date) => '${date.year}年';

  static String formatGranularitySectionTitle(
    Granularity granularity,
    String periodKey,
  ) {
    return switch (granularity) {
      Granularity.day => '当日 · $periodKey',
      Granularity.week => '本周 · $periodKey',
      Granularity.month => '本月 · $periodKey',
      Granularity.year => '本年 · $periodKey',
    };
  }

  static String formatPeriodBadge(Granularity granularity, String periodKey) {
    return '${granularity.label} · $periodKey';
  }

  static String formatScheduleRange(int startMinute, int endMinute) {
    return '${MinuteUtils.formatMinuteOfDay(startMinute)}–'
        '${MinuteUtils.formatMinuteOfDay(endMinute)}';
  }
}
