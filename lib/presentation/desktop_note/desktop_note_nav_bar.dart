import 'package:material_ui/material_ui.dart';

import '../../core/platform/desktop_note_bounds_store.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import 'desktop_note_mode_switch.dart';

/// Compact 34px date-navigation and view-mode switcher bar for the Desktop Note.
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
      height: 34,
      padding: EdgeInsets.symmetric(horizontal: tokens.space2 + 2),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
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
          final bool showModeLabels = width >= 410;
          final bool compactTodayPill = width < 305;
          final bool splitBlocked = snapshot.locked &&
              width < DesktopNoteWindowState.minSplitWidth &&
              snapshot.viewMode != DesktopNoteViewMode.split;
          final String fullDateText = snapshot.weekdayLabel.isEmpty
              ? snapshot.dateLabel
              : '${snapshot.dateLabel} ${snapshot.weekdayLabel}';

          return Row(
            children: <Widget>[
              _NavArrowButton(
                key: const ValueKey<String>('note_prev_day'),
                icon: Icons.chevron_left_rounded,
                tooltip: '前一天 (Alt+←)',
                onTap: () => onShiftDate(-1),
              ),
              const SizedBox(width: 2),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    fullDateText,
                    key: const ValueKey<String>('note_date_label'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.tabular(
                      (textTheme.bodyMedium ?? const TextStyle()).copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              _NavArrowButton(
                key: const ValueKey<String>('note_next_day'),
                icon: Icons.chevron_right_rounded,
                tooltip: '后一天 (Alt+→)',
                onTap: () => onShiftDate(1),
              ),
              const SizedBox(width: 4),
              _TodayPillButton(
                key: const ValueKey<String>('note_go_today'),
                isViewingToday: snapshot.isViewingToday,
                compact: compactTodayPill,
                baseLabel: baseLabel,
                onTap: onGoToday,
              ),
              SizedBox(width: tokens.space2),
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
              color: _hovered ? tokens.bgHover : tokens.bgSurface,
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

class _TodayPillButton extends StatefulWidget {
  const _TodayPillButton({
    super.key,
    required this.isViewingToday,
    required this.compact,
    required this.baseLabel,
    required this.onTap,
  });

  final bool isViewingToday;
  final bool compact;
  final TextStyle baseLabel;
  final VoidCallback onTap;

  @override
  State<_TodayPillButton> createState() => _TodayPillButtonState();
}

class _TodayPillButtonState extends State<_TodayPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool isToday = widget.isViewingToday;
    final String label = isToday
        ? (widget.compact ? '今' : '今日')
        : (widget.compact ? '今' : '回今日');

    return Tooltip(
      message: isToday ? '当前正在查看今日' : '返回今日 (Ctrl+T)',
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: isToday ? SystemMouseCursors.basic : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isToday ? null : widget.onTap,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isToday
                  ? tokens.bgCanvas
                  : (_hovered ? tokens.bgSelected : tokens.bgSurface),
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(
                color: isToday ? tokens.borderSubtle : tokens.accentPrimary,
                width: tokens.borderWidth,
              ),
            ),
            child: Text(
              label,
              style: widget.baseLabel.copyWith(
                fontSize: 10.5,
                fontWeight: isToday ? FontWeight.w400 : FontWeight.w600,
                color: isToday ? tokens.textMuted : tokens.accentPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
