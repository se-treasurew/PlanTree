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
    final String? span = formatWeekSpan(weekKey);
    return span == null ? weekKey : '$weekKey · $span';
  }

  static String? formatWeekSpan(String weekKey) {
    final LocalDateRange? range = PeriodKeyUtils.tryParseIsoWeekRange(weekKey);
    if (range == null) return null;
    return '${formatMonthDay(range.start)}–${formatMonthDay(range.end)}';
  }

  static String formatYearHeader(DateTime date) => '${date.year}年';

  static String formatGranularitySectionTitle(
    Granularity granularity,
    String periodKey, {
    bool isCurrentPeriod = true,
  }) {
    return switch (granularity) {
      Granularity.day => '当日 · $periodKey',
      Granularity.week => '${isCurrentPeriod ? '本周' : '该周'} · $periodKey',
      Granularity.month => '${isCurrentPeriod ? '本月' : '该月'} · $periodKey',
      Granularity.year => '${isCurrentPeriod ? '本年' : '该年'} · $periodKey',
    };
  }

  /// Returns a crisp month transition pill label (e.g. `12月` or `2027年1月`)
  /// for the 1st-of-month column inside a cross-month week board.
  static String formatMonthBoundaryLabel(
    DateTime date, {
    required bool crossYear,
  }) {
    if (crossYear && date.month == 1) {
      return '${date.year}年1月';
    }
    return '${date.month}月';
  }

  /// Returns an exact Monday–Sunday date span tooltip for [Granularity.week]
  /// badges (e.g. `2026-W49 · 11/30–12/06` or `2026-W01 · 2025/12/29–2026/01/04`),
  /// or `null` for non-week granularities.
  static String? formatWeekRangeTooltip(
    Granularity granularity,
    String periodKey,
  ) {
    if (granularity != Granularity.week) {
      return null;
    }
    final LocalDateRange? range = PeriodKeyUtils.tryParseIsoWeekRange(
      periodKey,
    );
    if (range == null) {
      return null;
    }
    if (range.start.year == range.end.year) {
      return '$periodKey · ${formatMonthDay(range.start)}–${formatMonthDay(range.end)}';
    }
    return '$periodKey · ${range.start.year}/${formatMonthDay(range.start)}–${range.end.year}/${formatMonthDay(range.end)}';
  }

  static String formatPeriodBadge(Granularity granularity, String periodKey) {
    return '${granularity.label} · $periodKey';
  }

  static String formatScheduleRange(int startMinute, int endMinute) {
    return '${MinuteUtils.formatMinuteOfDay(startMinute)}–'
        '${MinuteUtils.formatMinuteOfDay(endMinute)}';
  }
}
