import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../widgets/threshold_draggable.dart';

/// Shared drag payload between the Desktop Note task list, unscheduled chip
/// tray, and `00:00–24:00` timeline.
class DesktopNoteDragData {
  const DesktopNoteDragData({
    required this.task,
    required this.fromTimeline,
    this.grabOffset,
    this.cancelController,
  });

  final DesktopNoteTaskEntry task;
  final bool fromTimeline;
  final DragGrabOffset? grabOffset;
  final TimelineDragCancelController? cancelController;
}

/// Inset rounded inline quick-add input pill for the Desktop Note list pane.
class DesktopNoteQuickAddBar extends StatelessWidget {
  const DesktopNoteQuickAddBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.hintText,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool focused;
  final String hintText;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      child: AnimatedContainer(
        duration: tokens.hoverDuration,
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: focused ? tokens.bgSurface : tokens.bgCanvas,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: focused ? tokens.accentPrimary : tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.add_rounded,
              size: 15,
              color: focused ? tokens.accentPrimary : tokens.textMuted,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                key: const ValueKey<String>('note_quick_add_input'),
                controller: controller,
                focusNode: focusNode,
                style: textTheme.bodyMedium?.copyWith(fontSize: 12.5),
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => onSubmitted(),
                decoration: InputDecoration(
                  isDense: true,
                  filled: false,
                  hintText: hintText,
                  hintStyle: textTheme.bodyMedium?.copyWith(
                    fontSize: 12,
                    color: tokens.textMuted,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact 28px quiet footer bar with completed-task filter & overdue link.
class DesktopNoteFooterBar extends StatelessWidget {
  const DesktopNoteFooterBar({
    super.key,
    required this.doneCount,
    required this.overdueCount,
    required this.hideCompleted,
    required this.statusLabel,
    required this.onToggleHideCompleted,
    required this.onOpenOverdueInMainPanel,
  });

  final int doneCount;
  final int overdueCount;
  final bool hideCompleted;
  final String statusLabel;
  final VoidCallback onToggleHideCompleted;
  final VoidCallback onOpenOverdueInMainPanel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    return Container(
      height: 28,
      padding: EdgeInsets.symmetric(horizontal: tokens.space3),
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        border: Border(
          top: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: doneCount > 0
                  ? MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        key: const ValueKey<String>('note_toggle_completed'),
                        behavior: HitTestBehavior.opaque,
                        onTap: onToggleHideCompleted,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            hideCompleted ? '显示已完成 ($doneCount)' : '隐藏已完成',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.tabular(
                              baseLabel.copyWith(
                                fontSize: 11,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : Text(
                      statusLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.tabular(
                        baseLabel.copyWith(
                          fontSize: 10.5,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
            ),
          ),
          if (overdueCount > 0) ...<Widget>[
            const SizedBox(width: 8),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                key: const ValueKey<String>('note_overdue_link'),
                behavior: HitTestBehavior.opaque,
                onTap: onOpenOverdueInMainPanel,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.semanticOverdueBg,
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                  ),
                  child: Text(
                    '逾期 $overdueCount 项 →',
                    style: AppTheme.tabular(
                      baseLabel.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: tokens.semanticOverdue,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
