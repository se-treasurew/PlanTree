import 'package:material_ui/material_ui.dart';

import '../../domain/models/granularity.dart';
import 'period_formatters.dart';

/// Wraps [child] in a hover tooltip displaying the exact Monday–Sunday date
/// range whenever `(granularity, periodKey)` represents an ISO-8601 week.
class PeriodRangeTooltip extends StatelessWidget {
  const PeriodRangeTooltip({
    super.key,
    required this.granularity,
    required this.periodKey,
    required this.child,
  });

  final Granularity granularity;
  final String periodKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final String? tip =
        PeriodFormatters.formatWeekRangeTooltip(granularity, periodKey);
    if (tip == null) {
      return child;
    }
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 250),
      child: child,
    );
  }
}
