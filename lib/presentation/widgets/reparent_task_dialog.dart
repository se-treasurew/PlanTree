import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_item.dart';
import 'linear_surface_button.dart';
import 'period_formatters.dart';

/// Wraps the selected parent ID so `null` (detach to root) is distinguished
/// from dialog dismissal (`null` future result).
class ReparentChoice {
  const ReparentChoice(this.parentId);

  final String? parentId;
}

/// Dialog allowing a task to be re-attached to any legal live parent
/// (`parent.granularity > task.granularity`) or detached into a standalone root.
Future<ReparentChoice?> showReparentTaskDialog(
  BuildContext context, {
  required TaskItem task,
  required List<TaskItem> allLiveTasks,
}) {
  final List<TaskItem> candidates = allLiveTasks
      .where(
        (TaskItem c) =>
            !c.isDeleted &&
            c.id != task.id &&
            c.granularity.canBeParentOf(task.granularity),
      )
      .toList();

  return showDialog<ReparentChoice>(
    context: context,
    builder: (BuildContext dialogContext) {
      final AppTokens tokens = dialogContext.tokens;
      final TextTheme textTheme = Theme.of(dialogContext).textTheme;

      return Dialog(
        backgroundColor: tokens.bgSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420, maxHeight: 460),
          child: Padding(
            padding: EdgeInsets.all(tokens.space4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('重新挂载父任务', style: textTheme.titleLarge),
                SizedBox(height: tokens.space1),
                Text(
                  '为「${task.title}」选择更粗粒度的父节点或设为独立根节点。',
                  style: textTheme.bodySmall,
                ),
                SizedBox(height: tokens.space3),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: <Widget>[
                      _ParentOptionRow(
                        key: const ValueKey<String>('reparent_option_root'),
                        label: '无父任务（设为独立根节点）',
                        selected: task.parentId == null,
                        onTap: () => Navigator.of(dialogContext)
                            .pop(const ReparentChoice(null)),
                      ),
                      for (final TaskItem candidate in candidates)
                        _ParentOptionRow(
                          key: ValueKey<String>(
                            'reparent_option_${candidate.id}',
                          ),
                          label:
                              '[${PeriodFormatters.formatPeriodBadge(candidate.granularity, candidate.periodKey)}] ${candidate.title}',
                          selected: task.parentId == candidate.id,
                          onTap: () => Navigator.of(dialogContext)
                              .pop(ReparentChoice(candidate.id)),
                        ),
                      if (candidates.isEmpty)
                        Padding(
                          padding: EdgeInsets.only(top: tokens.space2),
                          child: Text(
                            '当前没有可用的更粗粒度父任务。',
                            style: textTheme.bodySmall?.copyWith(
                              color: tokens.textMuted,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: tokens.space3),
                Align(
                  alignment: Alignment.centerRight,
                  child: LinearSurfaceButton(
                    label: '取消',
                    onTap: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _ParentOptionRow extends StatefulWidget {
  const _ParentOptionRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ParentOptionRow> createState() => _ParentOptionRowState();
}

class _ParentOptionRowState extends State<_ParentOptionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          margin: const EdgeInsets.only(bottom: 4),
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space3,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? tokens.bgSelected
                : (_hovered ? tokens.bgHover : tokens.bgCanvas),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: widget.selected
                  ? tokens.accentPrimary
                  : tokens.borderSubtle,
              width: tokens.borderWidth,
            ),
          ),
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.tabular(
              Theme.of(context).textTheme.bodySmall!.copyWith(
                    color: widget.selected
                        ? tokens.accentPrimary
                        : tokens.textPrimary,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w400,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}
