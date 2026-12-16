import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../providers/planning_providers.dart';
import '../../widgets/linear_action_target.dart';

/// Keep closed occurrences outside the actionable lists and timeline. A hidden
/// tray has no subscription, even when another calendar changes the date.
class PlanningCalendar extends ConsumerWidget {
  const PlanningCalendar({
    super.key,
    required this.granularity,
    required this.child,
  });

  final Granularity granularity;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(planningRepositoryProvider) == null) return child;
    final visible = ref.watch(calendarHistoryVisibleProvider);
    final t = context.tokens;
    return LayoutBuilder(
      builder: (context, bounds) {
        final hide =
            MediaQuery.viewInsetsOf(context).bottom > 0 ||
            bounds.maxHeight < 230;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: child),
            if (!hide) ...[
              Divider(color: t.borderSubtle, height: t.borderWidth),
              ColoredBox(
                color: t.bgSurface,
                child: LinearActionTarget(
                  key: const ValueKey('calendar-history-toggle'),
                  onTap: ref
                      .read(calendarHistoryVisibleProvider.notifier)
                      .toggle,
                  checked: visible,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: t.space3,
                      vertical: t.space2,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.history,
                          size: 16,
                          color: visible ? t.accentPrimary : t.textSecondary,
                        ),
                        SizedBox(width: t.space2),
                        Expanded(
                          child: Text(
                            visible ? '历史安排 · 只读' : '显示历史安排',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        Icon(
                          visible ? Icons.expand_more : Icons.expand_less,
                          color: t.textSecondary,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (visible)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: (bounds.maxHeight * .23).clamp(54, 168),
                  ),
                  child: _CalendarVisits(granularity),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _CalendarVisits extends ConsumerWidget {
  const _CalendarVisits(this.scale);
  final Granularity scale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tokens;
    final style = AppTheme.tabular(Theme.of(context).textTheme.bodySmall!);
    final provider = calendarHistoryProvider(scale);
    return ref
        .watch(provider)
        .when(
          loading: () => LinearProgressIndicator(minHeight: t.borderWidth),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(provider),
            child: const Text('无法读取历史安排，点击重试'),
          ),
          data: (records) {
            if (records.isEmpty) {
              return Padding(
                padding: EdgeInsets.all(t.space3),
                child: Text('这个周期没有已改期或顺延的安排。', style: style),
              );
            }
            return ListView.builder(
              shrinkWrap: true,
              primary: false,
              itemCount: records.length,
              itemBuilder: (_, index) {
                final PlanRecord visit = records[index];
                return LinearActionTarget(
                  key: ValueKey('calendar-visit-${visit.id}'),
                  onTap: () => ref
                      .read(planningNavigationProvider.notifier)
                      .locate(visit.taskId, visit: visit),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: t.space3,
                      vertical: t.space2,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                visit.title,
                                style: style.copyWith(color: t.textPrimary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${visit.origin} → ${visit.destination}  ·  ${visit.description}',
                                style: style.copyWith(
                                  color: visit.wasOverdue
                                      ? t.semanticOverdue
                                      : t.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: t.textSecondary,
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
  }
}
