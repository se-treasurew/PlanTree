import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/granularity.dart';
import '../../domain/models/planning_snapshot.dart';
import '../../domain/repositories/planning_repository.dart';
import '../../domain/services/planning_projection_service.dart';
import 'day_view_providers.dart';
import 'shell_navigation_provider.dart';

/// Null keeps an unupgraded account on its original, fully editable tree.
final planningRepositoryProvider = Provider<PlanningWorkspaceRepository?>(
  (_) => null,
);

final currentPlanningProvider = StreamProvider.autoDispose<PlanningSnapshot>((
  ref,
) {
  ref.watch(localCalendarDayProvider);
  return ref.watch(planningRepositoryProvider)!.watchCurrent();
});

typedef PlanningLocation = ({bool classic, String? taskId, PlanRecord? visit});

class PlanningNavigation extends Notifier<PlanningLocation> {
  @override
  PlanningLocation build() => (classic: false, taskId: null, visit: null);

  void showClassic(bool value) =>
      state = (classic: value, taskId: state.taskId, visit: state.visit);

  void locate(String taskId, {PlanRecord? visit}) {
    state = (classic: false, taskId: taskId, visit: visit);
    ref.read(shellNavigationProvider.notifier).select(AppSection.treeReview);
  }
}

final planningNavigationProvider =
    NotifierProvider<PlanningNavigation, PlanningLocation>(
      PlanningNavigation.new,
    );

class CalendarHistoryVisibility extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
}

final calendarHistoryVisibleProvider =
    NotifierProvider<CalendarHistoryVisibility, bool>(
      CalendarHistoryVisibility.new,
    );

final calendarHistoryProvider = StreamProvider.autoDispose
    .family<List<PlanRecord>, Granularity>((ref, scale) {
      final date = ref.watch(selectedDateProvider);
      final keys = const PlanningProjectionService().calendarPeriods(
        scale,
        date,
      );
      return ref.watch(planningRepositoryProvider)!.watchPeriods(keys);
    });
