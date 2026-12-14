import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../../domain/services/period_calendar_service.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../widgets/period_overdue_button.dart';
import 'mobile_calendar_days.dart';
import 'mobile_calendar_goals.dart';
import 'mobile_calendar_year.dart';
import 'mobile_period_agenda.dart';
import 'mobile_period_details.dart';

class MobilePeriodChildren extends ConsumerStatefulWidget {
  const MobilePeriodChildren({
    super.key,
    required this.granularity,
    required this.date,
    required this.today,
    required this.calendar,
  });

  final Granularity granularity;
  final DateTime date;
  final DateTime today;
  final PeriodCalendar calendar;

  @override
  ConsumerState<MobilePeriodChildren> createState() =>
      _MobilePeriodChildrenState();
}

class _MobilePeriodChildrenState extends ConsumerState<MobilePeriodChildren> {
  bool _expanded = false;

  void _navigate(DateTime date, Granularity next) {
    ref.read(selectedDateProvider.notifier).selectDate(date);
    ref
        .read(shellNavigationProvider.notifier)
        .select(AppSection.fromGranularity(next));
  }

  void _select(DateTime date, Granularity? next) {
    final scale = widget.granularity;
    if (scale == Granularity.year && next != null) {
      _navigate(date, next);
      return;
    }
    ref.read(selectedDateProvider.notifier).selectDate(date);
    if (scale == Granularity.week) return;
    showMobilePeriodDetails(
      context,
      granularity: scale == Granularity.year
          ? Granularity.month
          : Granularity.day,
      anchor: date,
      next: next,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final scale = widget.granularity;
    final date = widget.date;
    final calendar = widget.calendar;
    final settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final next = settings.resolveDrillDownGranularity(scale);
    final week = scale == Granularity.week;
    final agenda = week ? calendar.days[date.weekday - 1] : null;
    final period = scale.periodKeyForDate(date);
    return CustomScrollView(
      key: PageStorageKey<String>('mobile_${scale.name}_$period'),
      slivers: [
        SliverToBoxAdapter(
          child: Row(
            children: [
              Expanded(
                child: MobileCalendarGoals(
                  granularity: scale,
                  goals: calendar.goals,
                  expanded: _expanded,
                  onToggle: () => setState(() => _expanded = !_expanded),
                ),
              ),
              if (ref.watch(overdueGoalsProvider(scale)).isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(right: tokens.space3),
                  child: PeriodOverdueButton(granularity: scale, mobile: true),
                ),
            ],
          ),
        ),
        if (_expanded)
          MobilePeriodTasks(
            tasks: calendar.goals,
            date: date,
            today: widget.today,
            emptyText: '当前周期暂无任务，可用右上角的加号添加',
          ),
        SliverToBoxAdapter(
          child: scale == Granularity.year
              ? MobileCalendarYear(
                  months: calendar.months,
                  date: date,
                  today: widget.today,
                  onSelect: (anchor) => _select(anchor, next),
                )
              : MobileCalendarDays(
                  days: calendar.days,
                  week: week,
                  date: date,
                  today: widget.today,
                  onSelect: (anchor) => _select(anchor, next),
                ),
        ),
        if (agenda != null) ...[
          SliverToBoxAdapter(
            child: MobileAgendaHeading(
              date: date,
              today: widget.today,
              granularity: Granularity.day,
              count: agenda.tasks.length,
              next: next,
              onOpen: next == null ? null : () => _navigate(date, next),
            ),
          ),
          MobilePeriodTasks(
            tasks: agenda.tasks,
            date: date,
            today: widget.today,
            emptyText: '当天暂无任务',
          ),
        ],
        SliverToBoxAdapter(child: SizedBox(height: tokens.space4)),
      ],
    );
  }
}
