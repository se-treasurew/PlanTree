part of 'mobile_period_header.dart';

class _PeriodTitle extends StatelessWidget {
  const _PeriodTitle({
    required this.date,
    required this.granularity,
    this.activity,
  });
  final String? activity;

  final DateTime date;
  final Granularity granularity;

  @override
  Widget build(BuildContext context) {
    final TextTheme type = Theme.of(context).textTheme;
    final (String title, String? subtitle) = switch (granularity) {
      Granularity.day => (
        '${date.month}月${date.day}日',
        '${date.year}年 · ${PeriodFormatters.weekdayZh(date.weekday)}',
      ),
      Granularity.week => (
        granularity.periodKeyForDate(date),
        PeriodFormatters.formatWeekSpan(granularity.periodKeyForDate(date)),
      ),
      Granularity.month => (
        PeriodFormatters.formatYearMonth(date.year, date.month),
        activity,
      ),
      Granularity.year => (PeriodFormatters.formatYearHeader(date), activity),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(title, style: AppTheme.tabular(type.titleLarge!)),
        ),
        if (subtitle != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              subtitle,
              style: AppTheme.tabular(type.bodySmall!)
                  .copyWith(color: context.tokens.textSecondary),
            ),
          ),
      ],
    );
  }
}
