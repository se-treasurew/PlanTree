import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import '../providers/day_view_providers.dart';
import '../providers/repository_providers.dart';
import 'period_formatters.dart';

/// The two states are independent. A deferred task can become overdue again.
class TaskPeriodMarkers extends ConsumerWidget {
  const TaskPeriodMarkers({
    super.key,
    required this.task,
    this.iconsOnly = false,
    this.showHistory = false,
  });

  final TaskItem task;
  final bool iconsOnly;
  final bool showHistory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(localCalendarDayProvider);
    final overdue = ref
        .watch(taskLifecycleServiceProvider)
        .isOverdue(task, today);
    final tokens = context.tokens;
    if (!overdue && task.deferCount == 0) return const SizedBox.shrink();
    return Wrap(
      spacing: tokens.space1,
      runSpacing: tokens.space1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (overdue)
          _mark(
            context,
            kind: 'overdue',
            label: '逾期',
            tooltip: '逾期 · ${task.periodKey}',
            icon: Icons.error_outline,
            background: tokens.semanticOverdueBg,
            foreground: tokens.semanticOverdue,
          ),
        if (task.deferCount > 0)
          _mark(
            context,
            kind: 'deferred',
            label: showHistory
                ? '顺延 ${task.deferCount} 次 · 来自 ${task.originalPeriodKey}'
                : '顺延自 ${PeriodFormatters.deferOrigin(task)}',
            tooltip: PeriodFormatters.deferHistory(task),
            icon: Icons.update_rounded,
            background: tokens.bgHover,
            foreground: tokens.textSecondary,
          ),
      ],
    );
  }

  Widget _mark(
    BuildContext context, {
    required String kind,
    required String label,
    required String tooltip,
    required IconData icon,
    required Color background,
    required Color foreground,
  }) {
    final tokens = context.tokens;
    return Tooltip(
      key: ValueKey('task_${kind}_${task.id}'),
      message: tooltip,
      child: iconsOnly
          ? Icon(icon, color: foreground, size: 14)
          : Container(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space1,
                vertical: tokens.borderWidth,
              ),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
              child: Text(
                label,
                style: AppTheme.tabular(Theme.of(context).textTheme.labelSmall!)
                    .copyWith(color: foreground, fontSize: 11),
              ),
            ),
    );
  }
}
