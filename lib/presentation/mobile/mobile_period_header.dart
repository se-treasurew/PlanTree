import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../providers/day_view_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../widgets/period_formatters.dart';
import '../widgets/period_picker_dialog.dart';
import 'mobile_period_navigation.dart';

class MobilePeriodHeader extends ConsumerWidget {
  const MobilePeriodHeader({
    super.key,
    required this.granularity,
    required this.date,
    required this.today,
    required this.settings,
    required this.onCreate,
  });

  final Granularity granularity;
  final DateTime date;
  final DateTime today;
  final AppSettings settings;
  final VoidCallback onCreate;

  Future<void> _pickPeriod(
    BuildContext context,
    SelectedDateNotifier dates,
  ) async {
    final String? selected = await showTargetPeriodPickerDialog(
      context,
      granularity: granularity,
      initialPeriodKey: granularity.periodKeyForDate(date),
      today: today,
      title: '选择周期',
    );
    final DateTime? start = selected == null
        ? null
        : granularity.tryParsePeriodRange(selected)?.start;
    if (start != null && context.mounted) dates.selectDate(start);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme typography = Theme.of(context).textTheme;
    final SelectedDateNotifier dates = ref.read(selectedDateProvider.notifier);
    final ShellNavigationNotifier navigation = ref.read(
      shellNavigationProvider.notifier,
    );
    final ButtonStyle touchIcon = IconButton.styleFrom(
      minimumSize: const Size.square(48),
      visualDensity: VisualDensity.standard,
    );
    final String title = switch (granularity) {
      Granularity.day => PeriodFormatters.formatDayHeader(date),
      Granularity.week => PeriodFormatters.formatWeekHeader(date),
      Granularity.month => PeriodFormatters.formatYearMonth(
        date.year,
        date.month,
      ),
      Granularity.year => PeriodFormatters.formatYearHeader(date),
    };
    final String currentLabel = switch (granularity) {
      Granularity.day => '今天',
      Granularity.week => '本周',
      Granularity.month => '本月',
      Granularity.year => '今年',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          bottom: BorderSide(
            width: tokens.borderWidth,
            color: tokens.borderSubtle,
          ),
        ),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              for (final Granularity scale in Granularity.values)
                if (settings.isGranularityVisible(scale))
                  Expanded(
                    child: Semantics(
                      selected: scale == granularity,
                      child: TextButton(
                        key: ValueKey<String>('mobile_scale_${scale.name}'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size.square(48),
                          backgroundColor: scale == granularity
                              ? tokens.bgSelected
                              : tokens.bgSurface,
                          foregroundColor: scale == granularity
                              ? tokens.accentPrimary
                              : tokens.textSecondary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              tokens.radiusMd,
                            ),
                          ),
                        ),
                        onPressed: () => navigation.select(
                          AppSection.fromGranularity(scale),
                        ),
                        child: Text(scale.label),
                      ),
                    ),
                  ),
            ],
          ),
          Padding(
            padding: EdgeInsets.all(tokens.space1),
            child: Row(
              children: <Widget>[
                IconButton(
                  key: const ValueKey<String>('mobile_previous_period'),
                  style: touchIcon,
                  color: tokens.textPrimary,
                  tooltip: '上一周期',
                  onPressed: () =>
                      shiftMobileSelectedDate(dates, granularity, -1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: TextButton(
                    key: const ValueKey<String>('mobile_period_picker'),
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.textPrimary,
                      minimumSize: const Size.square(48),
                    ),
                    onPressed: () => _pickPeriod(context, dates),
                    child: Text(
                      title,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.tabular(typography.titleLarge!),
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey<String>('mobile_next_period'),
                  style: touchIcon,
                  color: tokens.textPrimary,
                  tooltip: '下一周期',
                  onPressed: () =>
                      shiftMobileSelectedDate(dates, granularity, 1),
                  icon: const Icon(Icons.chevron_right),
                ),
                TextButton(
                  key: const ValueKey<String>('mobile_current_period'),
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.accentPrimary,
                    padding: EdgeInsets.symmetric(horizontal: tokens.space1),
                    minimumSize: const Size.square(48),
                  ),
                  onPressed: dates.goToToday,
                  child: Text(currentLabel),
                ),
                IconButton(
                  key: const ValueKey<String>('mobile_add_task'),
                  style: touchIcon,
                  color: tokens.accentPrimary,
                  tooltip: '新建任务',
                  onPressed: onCreate,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
