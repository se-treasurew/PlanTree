import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';

/// Sleek 36px inline quick-add input bar for the Desktop Today Note.
class DesktopNoteQuickAddBar extends StatelessWidget {
  const DesktopNoteQuickAddBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool focused;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: tokens.hoverDuration,
      height: 36,
      padding: EdgeInsets.symmetric(horizontal: tokens.space3),
      decoration: BoxDecoration(
        color: focused ? tokens.bgSelected : tokens.bgSurface,
        border: Border(
          bottom: BorderSide(
            color: focused ? tokens.accentPrimary : tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.add_rounded,
            size: 16,
            color: focused ? tokens.accentPrimary : tokens.textMuted,
          ),
          SizedBox(width: tokens.space2),
          Expanded(
            child: TextField(
              key: const ValueKey<String>('note_quick_add_input'),
              controller: controller,
              focusNode: focusNode,
              style: textTheme.bodyMedium?.copyWith(fontSize: 13),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmitted(),
              decoration: InputDecoration(
                isDense: true,
                filled: false,
                hintText: '添加今日任务，回车保存…',
                hintStyle: textTheme.bodyMedium?.copyWith(
                  fontSize: 12.5,
                  color: tokens.textMuted,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact 30px footer bar with local completed-task toggle and overdue badge.
class DesktopNoteFooterBar extends StatelessWidget {
  const DesktopNoteFooterBar({
    super.key,
    required this.doneCount,
    required this.overdueCount,
    required this.hideCompleted,
    required this.onToggleHideCompleted,
    required this.onOpenOverdueInMainPanel,
  });

  final int doneCount;
  final int overdueCount;
  final bool hideCompleted;
  final VoidCallback onToggleHideCompleted;
  final VoidCallback onOpenOverdueInMainPanel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    return Container(
      height: 30,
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
          if (doneCount > 0)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                key: const ValueKey<String>('note_toggle_completed'),
                behavior: HitTestBehavior.opaque,
                onTap: onToggleHideCompleted,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    hideCompleted ? '显示已完成 ($doneCount)' : '隐藏已完成',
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
          else
            Text(
              '仅显示今日任务',
              style: baseLabel.copyWith(fontSize: 11, color: tokens.textMuted),
            ),
          const Spacer(),
          if (overdueCount > 0)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                key: const ValueKey<String>('note_overdue_link'),
                behavior: HitTestBehavior.opaque,
                onTap: onOpenOverdueInMainPanel,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.semanticOverdueBg,
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                  ),
                  child: Text(
                    '逾期 $overdueCount 项 →',
                    style: AppTheme.tabular(
                      baseLabel.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: tokens.semanticOverdue,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
