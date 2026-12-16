import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/app_settings.dart';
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
    final location = ref.watch(planningNavigationProvider);
    final nav = ref.read(planningNavigationProvider.notifier);
    if (location.classic) {
      return Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.all(context.tokens.space1),
              child: LinearSurfaceButton(
                label: '返回双树',
                icon: Icons.account_tree_outlined,
                compact: true,
                touchTarget: mobile,
                onTap: () => nav.showClassic(false),
              ),
            ),
          ),
          Expanded(child: classic),
        ],
      );
    }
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
        data: (current) => PreviewWorkspace(
          key: ValueKey(location),
          initial: current,
          files: ref.watch(backupFileServiceProvider),
          repository: repo,
          createWorkspace: () => WorkspaceTreeController(
            current,
            workspace: repo,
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
