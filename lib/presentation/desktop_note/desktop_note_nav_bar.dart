import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_note_bounds_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_mode_switch.dart';

/// Unified lower band of the Desktop Note header providing date switching,
/// clear Today status vs return-to-today action, and the view-mode switch.
class DesktopNoteNavBar extends StatelessWidget {
  const DesktopNoteNavBar({
    super.key,
    required this.snapshot,
    required this.onShiftDate,
    required this.onGoToday,
    required this.onSelectViewMode,
  });

  final DesktopNoteSnapshot snapshot;
  final ValueChanged<int> onShiftDate;
  final VoidCallback onGoToday;
  final ValueChanged<DesktopNoteViewMode> onSelectViewMode;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final TextStyle baseLabel = textTheme.labelSmall ?? const TextStyle();

    return Container(
      height: 36,
      padding: const EdgeInsets.fromLTRB(8, 0, 10, 2),
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double width = constraints.maxWidth;
          final bool showModeLabels = width >= 415;
          final bool compactReturnPill = width < 310;
          final bool splitBlocked = snapshot.locked &&
              width < DesktopNoteWindowState.minSplitWidth &&
              snapshot.viewMode != DesktopNoteViewMode.split;

          return Row(
            children: <Widget>[
              _NavArrowButton(
                key: const ValueKey<String>('note_prev_day'),
                icon: Icons.chevron_left_rounded,
                tooltip: '前一天 (Alt+←)',
                onTap: () => onShiftDate(-1),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Text.rich(
                    TextSpan(
                      children: <InlineSpan>[
                        TextSpan(
                          text: snapshot.dateLabel,
                          style: AppTheme.tabular(
                            (textTheme.bodyMedium ?? const TextStyle()).copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (snapshot.weekdayLabel.isNotEmpty)
                          TextSpan(
                            text: ' ${snapshot.weekdayLabel}',
                            style: baseLabel.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: tokens.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    key: const ValueKey<String>('note_date_label'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              _NavArrowButton(
                key: const ValueKey<String>('note_next_day'),
                icon: Icons.chevron_right_rounded,
                tooltip: '后一天 (Alt+→)',
                onTap: () => onShiftDate(1),
              ),
              const SizedBox(width: 4),
              DesktopNoteTodayPill(
                key: const ValueKey<String>('note_go_today'),
                isViewingToday: snapshot.isViewingToday,
                compact: compactReturnPill,
                baseLabel: baseLabel,
                onTap: onGoToday,
              ),
              const SizedBox(width: 8),
              DesktopNoteModeSwitch(
                activeMode: snapshot.viewMode,
                showLabels: showModeLabels,
                splitBlocked: splitBlocked,
                onSelect: onSelectViewMode,
              ),
            ],
          );
        },
      ),
    );
  }
}

class _NavArrowButton extends StatefulWidget {
  const _NavArrowButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_NavArrowButton> createState() => _NavArrowButtonState();
}

class _NavArrowButtonState extends State<_NavArrowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered ? tokens.bgHover : tokens.bgCanvas,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: _hovered ? tokens.textPrimary : tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
