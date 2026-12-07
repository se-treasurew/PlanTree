import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import 'linear_surface_button.dart';
import 'period_formatters.dart';

typedef ScheduleOverlapEntry = ({String title, int startMinute, int endMinute});

Future<bool> showScheduleOverlapDialog(
  BuildContext context, {
  required String periodKey,
  required int startMinute,
  required int endMinute,
  required List<ScheduleOverlapEntry> conflicts,
  bool touchTarget = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => ScheduleOverlapDialog(
        periodKey: periodKey,
        startMinute: startMinute,
        endMinute: endMinute,
        conflicts: conflicts,
        touchTarget: touchTarget,
        onDecision: (bool proceed) => Navigator.pop(dialogContext, proceed),
      ),
    ) ??
    false;

class ScheduleOverlapDialog extends StatelessWidget {
  const ScheduleOverlapDialog({
    super.key,
    required this.periodKey,
    required this.startMinute,
    required this.endMinute,
    required this.conflicts,
    required this.onDecision,
    this.touchTarget = false,
    this.insetPadding,
  });

  final String periodKey;
  final int startMinute;
  final int endMinute;
  final List<ScheduleOverlapEntry> conflicts;
  final ValueChanged<bool> onDecision;
  final bool touchTarget;
  final EdgeInsets? insetPadding;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme text = Theme.of(context).textTheme;
    final String range = PeriodFormatters.formatScheduleRange(
      startMinute,
      endMinute,
    );
    return Dialog(
      elevation: 0,
      backgroundColor: tokens.bgSurface,
      insetPadding: insetPadding ?? EdgeInsets.all(tokens.space4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        side: BorderSide(color: tokens.borderSubtle, width: tokens.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: EdgeInsets.all(tokens.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('日程重叠', style: text.titleLarge),
              SizedBox(height: tokens.space2),
              Text(
                '拟排期 $periodKey $range',
                style: AppTheme.tabular(text.bodySmall!),
              ),
              SizedBox(height: tokens.space2),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: conflicts.length,
                  separatorBuilder: (_, _) => SizedBox(height: tokens.space2),
                  itemBuilder: (_, int index) {
                    final ScheduleOverlapEntry entry = conflicts[index];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(entry.title, style: text.bodyMedium),
                        Text(
                          PeriodFormatters.formatScheduleRange(
                            entry.startMinute,
                            entry.endMinute,
                          ),
                          style: AppTheme.tabular(text.bodySmall!),
                        ),
                      ],
                    );
                  },
                ),
              ),
              SizedBox(height: tokens.space3),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: tokens.space2,
                runSpacing: tokens.space2,
                children: <Widget>[
                  LinearSurfaceButton(
                    key: const ValueKey<String>('schedule_overlap_cancel'),
                    label: '返回调整',
                    touchTarget: touchTarget,
                    onTap: () => onDecision(false),
                  ),
                  LinearSurfaceButton(
                    key: const ValueKey<String>('schedule_overlap_save'),
                    label: '仍然保存',
                    touchTarget: touchTarget,
                    isPrimary: true,
                    onTap: () => onDecision(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
