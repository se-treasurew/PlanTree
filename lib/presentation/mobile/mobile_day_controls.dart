import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_goal_tree.dart';
import 'mobile_segment.dart';
import 'mobile_task_row.dart';

class MobileDayControls extends ConsumerWidget {
  const MobileDayControls({
    super.key,
    required this.date,
    required this.today,
    required this.timelineEnabled,
    required this.showTimeline,
    required this.selectTimeline,
  });

  final DateTime date;
  final DateTime today;
  final bool timelineEnabled;
  final bool showTimeline;
  final ValueChanged<bool> selectTimeline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final bool hasUpper = ref.watch(
      dayUpperReferenceSectionsProvider.select(
        (List<UpperReferenceSection> sections) => sections.isNotEmpty,
      ),
    );
    if (!timelineEnabled && !hasUpper) return const SizedBox.shrink();
    return SizedBox(
      width: double.infinity,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.space3,
          tokens.space2,
          tokens.space3,
          0,
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: tokens.space2,
          runSpacing: tokens.space1,
          children: <Widget>[
            if (timelineEnabled)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _viewButton(false, '清单'),
                  _viewButton(true, '时间轴'),
                ],
              ),
            if (hasUpper)
              LinearSurfaceButton(
                key: const ValueKey<String>('mobile_day_upper_goals'),
                onTap: () => _openGoals(context),
                icon: Icons.account_tree_outlined,
                label: '上层目标',
                touchTarget: true,
              ),
          ],
        ),
      ),
    );
  }

  Widget _viewButton(bool timeline, String label) => MobileSegment(
    key: ValueKey<String>(timeline ? 'mobile_day_timeline' : 'mobile_day_list'),
    selected: showTimeline == timeline,
    label: label,
    onPressed: () => selectTimeline(timeline),
  );

  void _openGoals(BuildContext context) {
    final AppTokens tokens = context.tokens;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        elevation: 0,
        backgroundColor: tokens.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(tokens.radiusLg),
          ),
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        builder: (_) => _UpperGoals(date: date, today: today),
      ),
    );
  }
}

class _UpperGoals extends ConsumerWidget {
  const _UpperGoals({required this.date, required this.today});

  final DateTime date;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TaskWorkflowHelper workflow = TaskWorkflowHelper(
      context: context,
      ref: ref,
      anchorDate: date,
      today: today,
      fullScreenEditor: true,
    );
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.all(tokens.space3),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '上层目标',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                tooltip: '关闭上层目标',
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          for (final UpperReferenceSection section in ref.watch(
            dayUpperReferenceSectionsProvider,
          )) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${section.granularity.label}任务',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  onPressed: () => workflow.openCreateDialog(
                    initialGranularity: section.granularity,
                    initialPeriodKey: section.periodKey,
                  ),
                  tooltip: '新建${section.granularity.label}任务',
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (section.tasks.isEmpty) const Text('当前周期暂无任务'),
            for (final TaskItem task in section.tasks)
              MobileTaskRow(
                task: task,
                anchorDate: date,
                today: today,
                onOpenRelations: () =>
                    showMobileTaskRelations(context, task, today),
              ),
          ],
        ],
      ),
    );
  }
}
