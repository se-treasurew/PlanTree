import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import 'task_color_mark.dart';
import 'task_tile_parts.dart';

/// Shared task title, note preview, and metadata badges with unified status
/// semantics across desktop tiles and touch rows.
class TaskTextContent extends StatelessWidget {
  const TaskTextContent({
    super.key,
    required this.task,
    this.parentTask,
    this.isOverdue = false,
    this.viewHidden = false,
    this.titleMaxLines,
    this.touchLayout = false,
    this.showNote = true,
    this.showPeriod = false,
    this.showReminder = false,
    this.showOverdueBadge = false,
  });

  final TaskItem task;
  final TaskItem? parentTask;
  final bool isOverdue;
  final bool viewHidden;
  final int? titleMaxLines;
  final bool touchLayout;
  final bool showNote;
  final bool showPeriod;
  final bool showReminder;
  final bool showOverdueBadge;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool finished = task.isDone || task.isCancelled;
    final Color titleColor = switch ((viewHidden, finished, isOverdue)) {
      (true, _, _) => tokens.textMuted,
      (_, true, _) => touchLayout ? tokens.textSecondary : tokens.textMuted,
      (_, _, true) => tokens.semanticOverdue,
      _ => tokens.textPrimary,
    };
    final String note = task.note?.trim() ?? '';
    return Column(
      mainAxisSize: touchLayout ? MainAxisSize.min : MainAxisSize.max,
      mainAxisAlignment: touchLayout
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TaskColorText(
          task.title,
          color: task.color,
          maxLines: titleMaxLines,
          overflow: titleMaxLines == null ? null : TextOverflow.ellipsis,
          style: textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
            color: titleColor,
            decoration: finished
                ? TextDecoration.lineThrough
                : TextDecoration.none,
            decorationColor: tokens.textMuted,
          ),
        ),
        if (showNote && note.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
        ],
        TaskMetaBadges(
          task: task,
          compactDefer: !touchLayout && task.granularity == Granularity.day,
          parentTask: parentTask,
          showPeriod: showPeriod,
          viewHidden: viewHidden,
          showReminder: showReminder,
          isOverdue: showOverdueBadge && isOverdue,
        ),
      ],
    );
  }
}
