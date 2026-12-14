import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/period_key_utils.dart';
import '../../providers/day_view_providers.dart';
import '../../widgets/linear_surface_button.dart';
import '../../widgets/mini_calendar_popover.dart';

/// The overview spans all scales, so the anchor determines four periods.
class TreeFilterPeriod extends ConsumerWidget {
  const TreeFilterPeriod({super.key, this.mobile = false});

  final bool mobile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final date = ref.watch(selectedDateProvider);
    final today = ref.watch(localCalendarDayProvider);
    final dates = ref.read(selectedDateProvider.notifier);
    final day = PeriodKeyUtils.formatDayKey(date);
    const hint = '显示顺延到所选日、所在周、月或年的任务，保留上级路径';
    return ColoredBox(
      color: tokens.bgCanvas,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space3,
          vertical: tokens.space1,
        ),
        child: Row(
          children: [
            Flexible(
              flex: mobile ? 3 : 1,
              fit: FlexFit.loose,
              child: LinearSurfaceButton(
                key: const ValueKey('tree_deferred_date'),
                icon: Icons.calendar_today_outlined,
                label: day,
                tooltip: hint,
                compact: true,
                touchTarget: mobile,
                onTap: () async {
                  final picked = await showMiniCalendarDialog(
                    context,
                    initialDate: date,
                    today: today,
                    title: '选择顺延到的日期',
                  );
                  if (picked != null && context.mounted) {
                    dates.selectDate(picked);
                  }
                },
              ),
            ),
            SizedBox(width: tokens.space2),
            LinearSurfaceButton(
              label: '今天',
              onTap: date == today ? null : dates.goToToday,
              touchTarget: mobile,
              compact: true,
            ),
            if (!mobile) ...[
              SizedBox(width: tokens.space3),
              Expanded(
                flex: 3,
                child: Text(
                  hint,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: tokens.textSecondary),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
