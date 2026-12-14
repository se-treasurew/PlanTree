import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/services/period_calendar_service.dart';
import '../providers/day_view_providers.dart';
import '../providers/shell_navigation_provider.dart';
import 'mobile_period_agenda.dart';

Future<void> showMobilePeriodDetails(
  BuildContext context, {
  required Granularity granularity,
  required DateTime anchor,
  Granularity? next,
}) {
  final tokens = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    elevation: 0,
    backgroundColor: tokens.bgSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.radiusLg),
      ),
      side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
    ),
    builder: (context) => FractionallySizedBox(
      heightFactor: MediaQuery.orientationOf(context) == Orientation.landscape
          ? 0.88
          : 0.60,
      child: MobilePeriodDetails(
        granularity: granularity,
        anchor: anchor,
        next: next,
      ),
    ),
  );
}

class MobilePeriodDetails extends ConsumerWidget {
  const MobilePeriodDetails({
    super.key,
    required this.granularity,
    required this.anchor,
    this.next,
  });

  final Granularity granularity;
  final DateTime anchor;
  final Granularity? next;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(localCalendarDayProvider);
    final period = granularity.periodKeyForDate(anchor);
    return SafeArea(
      top: false,
      child: ref
          .watch(allLiveTasksProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(allLiveTasksProvider),
                child: const Text('无法读取任务，点此重试'),
              ),
            ),
            data: (all) {
              final tasks = PeriodCalendarService.tasksFor(
                all,
                granularity,
                period,
              );
              final target = next;
              return Column(
                children: [
                  MobileAgendaHeading(
                    date: anchor,
                    today: today,
                    granularity: granularity,
                    count: tasks.length,
                    next: target,
                    onOpen: target == null
                        ? null
                        : () {
                            final navigation = ref.read(
                              shellNavigationProvider.notifier,
                            );
                            ref
                                .read(selectedDateProvider.notifier)
                                .selectDate(anchor);
                            Navigator.of(context).pop();
                            navigation.select(
                              AppSection.fromGranularity(target),
                            );
                          },
                    onClose: () => Navigator.of(context).pop(),
                  ),
                  Divider(
                    height: context.tokens.borderWidth,
                    color: context.tokens.borderSubtle,
                  ),
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        MobilePeriodTasks(
                          tasks: tasks,
                          date: anchor,
                          today: today,
                          emptyText: '当前周期暂无任务',
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
    );
  }
}
