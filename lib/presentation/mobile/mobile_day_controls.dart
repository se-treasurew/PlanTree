import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../providers/day_view_providers.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/task_workflow_helper.dart';
import 'mobile_segment.dart';
import 'mobile_task_relations_dialog.dart';
import 'mobile_task_row.dart';

part 'mobile_day_upper_goals.dart';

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
        builder: (_) => FractionallySizedBox(
          heightFactor: 0.72,
          child: _UpperGoals(date: date, today: today),
        ),
      ),
    );
  }
}
