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
import 'mobile_segment.dart';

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
    final Size target = Size.square(tokens.touchTargetMin);
    final ButtonStyle touchIcon = IconButton.styleFrom(
      minimumSize: target,
      visualDensity: VisualDensity.standard,
    );
    final String currentLabel = switch (granularity) {
      Granularity.day => '今天',
      Granularity.week => '本周',
      Granularity.month => '本月',
      Granularity.year => '今年',
    };
    final Widget current = TextButton(
      key: const ValueKey<String>('mobile_current_period'),
      style: TextButton.styleFrom(
        foregroundColor: tokens.accentPrimary,
        padding: EdgeInsets.symmetric(horizontal: tokens.space1),
        minimumSize: target,
        visualDensity: VisualDensity.standard,
      ),
      onPressed: dates.goToToday,
      child: Text(currentLabel, maxLines: 1),
    );
    final Widget scales = Row(
      children: <Widget>[
        for (final Granularity scale in Granularity.values)
          if (settings.isGranularityVisible(scale))
            Expanded(
              child: MobileSegment(
                key: ValueKey<String>('mobile_scale_${scale.name}'),
                label: scale.label,
                selected: scale == granularity,
                onPressed: () =>
                    navigation.select(AppSection.fromGranularity(scale)),
              ),
            ),
      ],
    );
    return Container(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          bottom: BorderSide(
            width: tokens.borderWidth,
            color: tokens.borderSubtle,
          ),
        ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space2,
        vertical: tokens.space1,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Reserve a full period label even when system text is enlarged.
          final double titleWidth =
              MediaQuery.textScalerOf(context)
                  .scale(typography.titleLarge!.fontSize!) *
              9;
          final double rowWidth = target.width * 4 + titleWidth;
          final bool compact = constraints.maxWidth < rowWidth;
          final double scalesWidth = target.width * 4 + tokens.space6;
          final bool inline =
              constraints.maxWidth >= rowWidth + scalesWidth + tokens.space2;
          final Widget periods = Row(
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
                    minimumSize: target,
                    visualDensity: VisualDensity.standard,
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: () => _pickPeriod(context, dates),
                  child: _PeriodTitle(date: date, granularity: granularity),
                ),
              ),
              IconButton(
                key: const ValueKey<String>('mobile_next_period'),
                style: touchIcon,
                color: tokens.textPrimary,
                tooltip: '下一周期',
                onPressed: () => shiftMobileSelectedDate(dates, granularity, 1),
                icon: const Icon(Icons.chevron_right),
              ),
              if (!compact) current,
              IconButton(
                key: const ValueKey<String>('mobile_add_task'),
                style: IconButton.styleFrom(
                  minimumSize: target,
                  visualDensity: VisualDensity.standard,
                  foregroundColor: tokens.bgSurface,
                  backgroundColor: tokens.accentPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tokens.radiusMd),
                  ),
                ),
                tooltip: '新建任务',
                onPressed: onCreate,
                icon: const Icon(Icons.add),
              ),
            ],
          );
          if (inline) {
            return Row(
              children: <Widget>[
                Expanded(child: periods),
                SizedBox(width: tokens.space2),
                SizedBox(width: scalesWidth, child: scales),
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              periods,
              SizedBox(height: tokens.space1),
              Row(
                children: <Widget>[
                  Expanded(child: scales),
                  if (compact) current,
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PeriodTitle extends StatelessWidget {
  const _PeriodTitle({required this.date, required this.granularity});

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
        null,
      ),
      Granularity.year => (PeriodFormatters.formatYearHeader(date), null),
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
