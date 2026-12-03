import '../../domain/models/granularity.dart';
import '../providers/day_view_providers.dart';

void shiftMobileSelectedDate(
  SelectedDateNotifier dates,
  Granularity granularity,
  int delta,
) {
  switch (granularity) {
    case Granularity.day:
      dates.shiftDays(delta);
    case Granularity.week:
      dates.shiftWeeks(delta);
    case Granularity.month:
      dates.shiftMonths(delta);
    case Granularity.year:
      dates.shiftYears(delta);
  }
}
