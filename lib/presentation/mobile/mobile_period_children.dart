import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/shell_navigation_provider.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_color_mark.dart';
import 'mobile_period_details.dart';

class MobilePeriodChildren extends ConsumerWidget {
  const MobilePeriodChildren({
    super.key,
    required this.granularity,
    required this.date,
    required this.today,
    required this.tasks,
  });

  final Granularity granularity;
  final DateTime date;
  final DateTime today;
  final List<TaskItem> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final Granularity child = granularity == Granularity.year
        ? Granularity.month
        : Granularity.day;
    final Map<String, List<TaskItem>> byPeriod = <String, List<TaskItem>>{};
    for (final TaskItem task in tasks) {
      if (task.granularity == child) {
        (byPeriod[task.periodKey] ??= <TaskItem>[]).add(task);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.space1,
            tokens.space2,
            tokens.space1,
            tokens.space3,
          ),
          child: Text(
            child == Granularity.month ? '月份' : '日期',
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: tokens.textSecondary),
          ),
        ),
        for (final DateTime anchor in _childAnchors())
          _ChildPeriod(
            granularity: child,
            anchor: anchor,
            tasks:
                byPeriod[child.periodKeyForDate(anchor)] ?? const <TaskItem>[],
            onOpen: () => _open(context, ref, child, anchor),
          ),
      ],
    );
  }

  Iterable<DateTime> _childAnchors() sync* {
    if (granularity == Granularity.year) {
      for (int month = 1; month <= 12; month++) {
        yield DateTime(date.year, month);
      }
      return;
    }
    final DateTime start = granularity
        .tryParsePeriodRange(granularity.periodKeyForDate(date))!
        .start;
    final int length = granularity == Granularity.week
        ? 7
        : DateTime(date.year, date.month + 1, 0).day;
    for (int day = 0; day < length; day++) {
      yield DateTime(start.year, start.month, start.day + day);
    }
  }

  void _open(
    BuildContext context,
    WidgetRef ref,
    Granularity child,
    DateTime anchor,
  ) {
    final AppSettings settings =
        ref.read(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final Granularity? next = settings.resolveDrillDownGranularity(granularity);
    if (next != null) {
      ref.read(selectedDateProvider.notifier).selectDate(anchor);
      ref
          .read(shellNavigationProvider.notifier)
          .select(AppSection.fromGranularity(next));
    } else {
      showDialog<void>(
        context: context,
        builder: (_) => MobilePeriodDetails(
          granularity: child,
          anchor: anchor,
          today: today,
        ),
      );
    }
  }
}

class _ChildPeriod extends StatelessWidget {
  const _ChildPeriod({
    required this.granularity,
    required this.anchor,
    required this.tasks,
    required this.onOpen,
  });

  final Granularity granularity;
  final DateTime anchor;
  final List<TaskItem> tasks;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme type = Theme.of(context).textTheme;
    final bool day = granularity == Granularity.day;
    final String title = day
        ? '${PeriodFormatters.formatMonthDay(anchor)}  ${PeriodFormatters.weekdayZh(anchor.weekday)}'
        : '${anchor.month}月';
    final TextStyle? previewStyle = type.bodySmall?.copyWith(color: tokens.textSecondary);
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.space1),
      child: Material(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        child: InkWell(
          key: ValueKey<String>(
            'mobile_period_${granularity.periodKeyForDate(anchor)}',
          ),
          onTap: onOpen,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          child: Container(
            constraints: BoxConstraints(minHeight: tokens.touchTargetMin),
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space2,
              vertical: tokens.space2,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: AppTheme.tabular(
                          type.bodyMedium!.copyWith(
                            color: tokens.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (tasks.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Row(
                          children: <Widget>[
                            for (final (index, task) in tasks.take(2).indexed) ...<Widget>[
                              if (index > 0) Text(' · ', style: previewStyle),
                              Flexible(
                                child: TaskColorText(
                                  task.title,
                                  color: task.color,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: previewStyle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (tasks.isNotEmpty) ...<Widget>[
                  SizedBox(width: tokens.space2),
                  Text(
                    '${tasks.length} 项',
                    style: AppTheme.tabular(
                      type.labelSmall!.copyWith(color: tokens.textSecondary),
                    ),
                  ),
                ],
                SizedBox(width: tokens.space1),
                Icon(Icons.chevron_right, color: tokens.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
