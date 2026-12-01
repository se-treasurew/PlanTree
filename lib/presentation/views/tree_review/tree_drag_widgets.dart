import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/period_formatters.dart';
import '../../widgets/threshold_draggable.dart';

/// Drag payload carried when reparenting a node inside [TreeReviewView]
/// (both visual Tree Graph mode and indented List mode).
class TreeNodeDragData {
  const TreeNodeDragData({
    required this.task,
    required this.cancelController,
  });

  final TaskItem task;
  final TimelineDragCancelController cancelController;
}

/// Crisp Light floating feedback card following the cursor while dragging a
/// node to reparent it inside the Target Tree.
class TreeDragFeedbackCard extends StatelessWidget {
  const TreeDragFeedbackCard({super.key, required this.task});

  final TaskItem task;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 236),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space3,
          vertical: tokens.space2,
        ),
        decoration: BoxDecoration(
          color: tokens.bgSelected,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: tokens.accentPrimary,
            width: tokens.borderWidth,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.bgSurface,
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                  ),
                  child: Text(
                    PeriodFormatters.formatPeriodBadge(
                      task.granularity,
                      task.periodKey,
                    ),
                    style: AppTheme.tabular(
                      textTheme.labelSmall!.copyWith(
                        fontSize: 10.5,
                        color: tokens.accentPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: tokens.space2),
                Flexible(
                  child: Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '拖至更粗粒度节点 · 边缘自动滚屏 / 右键拖画布 · Esc 取消',
              style: textTheme.labelSmall?.copyWith(
                fontSize: 10,
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top-center Crisp Light drop target allowing a dragged child node to be
/// detached into a standalone root node (`parent_id = null`).
class TreeDetachRootDropZone extends StatelessWidget {
  const TreeDetachRootDropZone({
    super.key,
    required this.onDetachToRoot,
  });

  final ValueChanged<TaskItem> onDetachToRoot;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DragTarget<TreeNodeDragData>(
      key: const ValueKey<String>('tree_detach_root_drop_zone'),
      onWillAcceptWithDetails: (DragTargetDetails<TreeNodeDragData> details) {
        return details.data.task.parentId != null &&
            !details.data.cancelController.isCancelled;
      },
      onAcceptWithDetails: (DragTargetDetails<TreeNodeDragData> details) {
        if (details.data.cancelController.consumeCancelled()) {
          return;
        }
        onDetachToRoot(details.data.task);
      },
      builder: (
        BuildContext _,
        List<TreeNodeDragData?> candidateData,
        _,
      ) {
        final bool hovered = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space4,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: hovered ? tokens.bgSelected : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: hovered ? tokens.accentPrimary : tokens.borderStrong,
              width: hovered ? 1.5 : tokens.borderWidth,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.link_off_rounded,
                size: 14,
                color: hovered ? tokens.accentPrimary : tokens.textSecondary,
              ),
              SizedBox(width: tokens.space2),
              Text(
                hovered ? '松开解除父节点关联（设为独立根节点）' : '拖至此处设为独立根节点',
                style: textTheme.labelMedium?.copyWith(
                  color: hovered ? tokens.accentPrimary : tokens.textPrimary,
                  fontWeight: hovered ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
