import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/app_settings.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../mobile/mobile_period_details.dart';
import '../../providers/day_view_providers.dart';
import '../../providers/planning_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/shell_navigation_provider.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/period_detail_dialog.dart';
import '../../widgets/task_workflow_helper.dart';
import 'preview_controller.dart';
import 'preview_node.dart';
import 'preview_workspace.dart';

// Keep display preferences when a calendar replaces the tree in the shell.
// A repository change (including sign-out) starts a new workspace session.
final _layerSessionProvider = Provider<WorkspaceLayerSession>((ref) {
  ref.watch(planningRepositoryProvider);
  return WorkspaceLayerSession();
});

class WorkspaceTree extends ConsumerWidget {
  const WorkspaceTree({super.key, this.mobile = false});
  final bool mobile;

  void _openCalendar(BuildContext context, WidgetRef ref, TaskItem task) {
    final settings =
        ref.read(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final scale = task.granularity;
    final date = ref.read(selectedDateProvider);
    final anchor = scale.periodKeyForDate(date) == task.periodKey
        ? date
        : scale.tryParsePeriodRange(task.periodKey)!.start;
    if (!settings.isGranularityVisible(scale)) {
      unawaited(
        mobile
            ? showMobilePeriodDetails(
                context,
                granularity: scale,
                anchor: anchor,
              )
            : showPeriodDetailDialog(
                context,
                granularity: scale,
                periodKey: task.periodKey,
                anchorDate: anchor,
              ),
      );
      return;
    }
    ref.read(selectedDateProvider.notifier).selectDate(anchor);
    ref
        .read(shellNavigationProvider.notifier)
        .select(AppSection.fromGranularity(scale));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(planningRepositoryProvider);
    final session = ref.watch(_layerSessionProvider);
    final location = ref.watch(planningNavigationProvider);
    final data = repo == null
        ? ref.watch(currentTaskTreeProvider)
        : ref.watch(currentPlanningProvider(repo));
    return PlanningCalendarViews(
      settings:
          ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults,
      child: data.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: LinearSurfaceButton(
            label: '无法读取规划，点击重试',
            onTap: () {
              if (repo == null) {
                ref.invalidate(allLiveTasksProvider);
              } else {
                ref.invalidate(currentPlanningProvider(repo));
              }
            },
          ),
        ),
        data: (current) => _PlanningPane(
          key: ValueKey((repo, location)),
          snapshot: current,
          createWorkspace: () => WorkspaceTreeController(
            current,
            workspace: repo,
            taskWorkflow: repo == null
                ? (anchor) => TaskWorkflowHelper(
                    context: context,
                    ref: ref,
                    anchorDate: anchor,
                    today: ref.read(localCalendarDayProvider),
                    fullScreenEditor: mobile,
                  )
                : null,
            layerSession: session,
            anchor: ref.read(selectedDateProvider),
            taskId: location.taskId,
            visit: location.visit,
            openCalendar: (task) => _openCalendar(context, ref, task),
            openSettings: () => ref
                .read(shellNavigationProvider.notifier)
                .select(AppSection.settings),
          ),
        ),
      ),
    );
  }
}

class _PlanningPane extends ConsumerStatefulWidget {
  const _PlanningPane({
    super.key,
    required this.snapshot,
    required this.createWorkspace,
  });
  final PlanningSnapshot snapshot;
  final WorkspaceTreeController Function() createWorkspace;

  @override
  ConsumerState<_PlanningPane> createState() => _PlanningPaneState();
}

/// Keep the cameras and selection across live updates to the same workspace.
class _PlanningPaneState extends ConsumerState<_PlanningPane> {
  late final _controller = widget.createWorkspace();

  @override
  void didUpdateWidget(_PlanningPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.snapshot != oldWidget.snapshot) {
      _controller.refresh(widget.snapshot);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PreviewWorkspace(
    workspaceController: _controller,
    files: ref.watch(backupFileServiceProvider),
  );
}
