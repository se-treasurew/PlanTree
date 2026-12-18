import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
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
import 'preview_controller.dart';
import 'preview_node.dart';
import 'preview_workspace.dart';
import 'workspace_view_tabs.dart';

// Keep display preferences when a calendar replaces the tree in the shell.
// A repository change (including sign-out) starts a new workspace session.
final _layerSessionProvider = Provider<WorkspaceLayerSession>((ref) {
  ref.watch(planningRepositoryProvider);
  return WorkspaceLayerSession();
});

class WorkspaceTree extends ConsumerWidget {
  const WorkspaceTree({super.key, required this.classic, this.mobile = false});

  final Widget classic;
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
    if (repo == null) return classic;
    final session = ref.watch(_layerSessionProvider);
    final location = ref.watch(planningNavigationProvider);
    final nav = ref.read(planningNavigationProvider.notifier);
    final data = ref.watch(currentPlanningProvider);
    return PlanningCalendarViews(
      settings:
          ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults,
      child: data.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: LinearSurfaceButton(
            label: '无法读取规划，点击重试',
            onTap: () => ref.invalidate(currentPlanningProvider),
          ),
        ),
        data: (current) => _TreePanes(
          key: ValueKey((repo, location.taskId, location.visit)),
          classic: classic,
          showClassic: location.classic,
          snapshot: current,
          createWorkspace: () => WorkspaceTreeController(
            current,
            workspace: repo,
            layerSession: session,
            anchor: ref.read(selectedDateProvider),
            taskId: location.taskId,
            visit: location.visit,
            openClassic: () => nav.showClassic(true),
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

class _TreePanes extends ConsumerStatefulWidget {
  const _TreePanes({
    super.key,
    required this.classic,
    required this.showClassic,
    required this.snapshot,
    required this.createWorkspace,
  });
  final Widget classic;
  final bool showClassic;
  final PlanningSnapshot snapshot;
  final WorkspaceTreeController Function() createWorkspace;

  @override
  ConsumerState<_TreePanes> createState() => _TreePanesState();
}

/// Mount classic only on first use. Keep the live cameras, list offsets and
/// fold state when switching, without watching month history in the background.
class _TreePanesState extends ConsumerState<_TreePanes> {
  late final _controller = widget.createWorkspace();
  bool _visitedClassic = false;

  @override
  void didUpdateWidget(_TreePanes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showClassic) {
      if (!oldWidget.showClassic) _controller.pauseHistory();
    } else if (oldWidget.showClassic || widget.snapshot != oldWidget.snapshot) {
      _controller.refresh(widget.snapshot);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _switch(TreePerspective? next) {
    if (next == null) return;
    // An edit made in classic may have moved the selected task to a new month.
    if (_controller.data != widget.snapshot) {
      _controller.refresh(widget.snapshot);
    }
    _controller.switchPerspective(next);
    ref.read(planningNavigationProvider.notifier).showClassic(false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    _visitedClassic |= widget.showClassic;
    return Stack(
      fit: StackFit.expand,
      children: [
        Visibility(
          visible: !widget.showClassic,
          maintainState: true,
          child: PreviewWorkspace(
            workspaceController: _controller,
            files: ref.watch(backupFileServiceProvider),
          ),
        ),
        if (_visitedClassic)
          Visibility(
            visible: widget.showClassic,
            maintainState: true,
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, bounds) {
                    final mobile =
                        Theme.of(context).platform == TargetPlatform.android;
                    final compact = mobile || bounds.maxWidth < 640;
                    return ColoredBox(
                      color: t.bgSurface,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: t.space1,
                          horizontal: compact ? t.space1 : t.space3,
                        ),
                        child: WorkspaceViewTabs(
                          selected: null,
                          onSelect: _switch,
                          touch: compact,
                          compact: compact,
                        ),
                      ),
                    );
                  },
                ),
                Divider(height: t.borderWidth, color: t.borderSubtle),
                Expanded(child: widget.classic),
              ],
            ),
          ),
      ],
    );
  }
}
