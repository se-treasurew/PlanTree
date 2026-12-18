import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/granularity.dart';
import '../../domain/models/planning_snapshot.dart';
import '../../domain/repositories/planning_repository.dart';
import '../../domain/services/planning_projection_service.dart';
import 'day_view_providers.dart';
import 'shell_navigation_provider.dart';

/// Null means this account still syncs ordinary tasks only. The two views
/// remain available without opting into planning storage or history.
final planningRepositoryProvider = Provider<PlanningWorkspaceRepository?>(
  (_) => null,
);

final currentPlanningProvider = StreamProvider.autoDispose
    .family<PlanningSnapshot, PlanningWorkspaceRepository>((ref, repository) {
      ref.watch(localCalendarDayProvider);
      return repository.watchCurrent();
    });

// Share the calendar stream with the editor, including parent candidates.
// The projection itself has no planning write or backup capabilities.
final currentTaskTreeProvider = Provider.autoDispose((ref) {
  final today = ref.watch(localCalendarDayProvider);
  return ref
      .watch(allLiveTasksProvider)
      .whenData((tasks) => PlanningSnapshot(tasks: tasks, today: today));
});

typedef PlanningLocation = ({String? taskId, PlanRecord? visit});

class PlanningNavigation extends Notifier<PlanningLocation> {
  @override
  PlanningLocation build() => (taskId: null, visit: null);

  void locate(String taskId, {PlanRecord? visit}) {
    state = (taskId: taskId, visit: visit);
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
