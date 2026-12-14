import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/period_range_tooltip.dart';
import '../../widgets/task_period_markers.dart';
import 'tree_graph_parts.dart';

/// Keep the current period and the original period together. The collapse
/// control lives outside this row, so the label cannot cover its hit target.
class TreeNodePeriodHeader extends StatelessWidget {
  const TreeNodePeriodHeader({
    super.key,
    required this.task,
    required this.hidden,
    this.mobile = false,
  });

  final TaskItem task;
  final bool hidden;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: tokens.space1,
        children: [
          PeriodRangeTooltip(
            granularity: task.granularity,
            periodKey: task.periodKey,
            child: TreeGraphBadge(
              label: PeriodFormatters.formatPeriodBadge(
                task.granularity,
                task.periodKey,
              ),
              background: hidden ? tokens.bgCanvas : tokens.bgSelected,
              foreground: hidden ? tokens.textMuted : tokens.accentPrimary,
            ),
          ),
          TaskPeriodMarkers(task: task),
          if (hidden)
            TreeGraphBadge(
              label: mobile ? '已隐藏' : '视图已隐藏',
              background: tokens.bgCanvas,
              foreground: tokens.textMuted,
              bordered: true,
            ),
        ],
      ),
    );
  }
}
