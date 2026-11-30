import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';

/// Shows a calm soft-indigo `今天` status pill when viewing today, and a clear
/// neutral bordered `↩ 今日` action button when browsing any other date.
class DesktopNoteTodayPill extends StatefulWidget {
  const DesktopNoteTodayPill({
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
  State<DesktopNoteTodayPill> createState() => _DesktopNoteTodayPillState();
}

class _DesktopNoteTodayPillState extends State<DesktopNoteTodayPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    if (widget.isViewingToday) {
      return Tooltip(
        message: '当前正在查看今日',
        waitDuration: const Duration(milliseconds: 350),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 5.5 : 6.5, vertical: 2.5),
          decoration: BoxDecoration(
            color: tokens.bgSelected,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
          ),
          child: Text(
            widget.compact ? '今' : '今天',
            style: widget.baseLabel.copyWith(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: tokens.accentPrimary,
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: '返回今日 (Ctrl+T)',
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
            padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
            decoration: BoxDecoration(
              color: _hovered ? tokens.bgHover : tokens.bgSurface,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(
                color: _hovered ? tokens.textSecondary : tokens.borderStrong,
                width: tokens.borderWidth,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.undo_rounded, size: 11, color: _hovered ? tokens.accentPrimary : tokens.textSecondary),
                const SizedBox(width: 2.5),
                Text(
                  widget.compact ? '今' : '今日',
                  style: widget.baseLabel.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Borderless recessed Linear three-segment view-mode switcher.
class DesktopNoteModeSwitch extends StatelessWidget {
  const DesktopNoteModeSwitch({
    super.key,
    required this.activeMode,
    required this.showLabels,
    required this.splitBlocked,
    required this.onSelect,
  });

  final DesktopNoteViewMode activeMode;
  final bool showLabels;
  final bool splitBlocked;
  final ValueChanged<DesktopNoteViewMode> onSelect;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: tokens.bgHover,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ModeSegment(
            key: const ValueKey<String>('note_mode_list'),
            icon: Icons.checklist_rounded,
            label: '清单',
            tooltip: '清单视图',
            selected: activeMode == DesktopNoteViewMode.list,
            showLabel: showLabels,
            onTap: () => onSelect(DesktopNoteViewMode.list),
          ),
          _ModeSegment(
            key: const ValueKey<String>('note_mode_timeline'),
            icon: Icons.schedule_outlined,
            label: '时间轴',
            tooltip: '时间轴视图（00:00–24:00）',
            selected: activeMode == DesktopNoteViewMode.timeline,
            showLabel: showLabels,
            onTap: () => onSelect(DesktopNoteViewMode.timeline),
          ),
          _ModeSegment(
            key: const ValueKey<String>('note_mode_split'),
            icon: Icons.vertical_split_outlined,
            label: '双栏',
            tooltip: splitBlocked
                ? '窗口已锁定，解锁后可展开双栏视图'
                : '双栏视图（左清单 + 右时间轴）',
            selected: activeMode == DesktopNoteViewMode.split,
            showLabel: showLabels,
            disabled: splitBlocked,
            onTap: splitBlocked
                ? null
                : () => onSelect(DesktopNoteViewMode.split),
          ),
        ],
      ),
    );
  }
}

class _ModeSegment extends StatefulWidget {
  const _ModeSegment({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.showLabel,
    required this.onTap,
    this.disabled = false,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool selected;
  final bool showLabel;
  final VoidCallback? onTap;
  final bool disabled;

  @override
  State<_ModeSegment> createState() => _ModeSegmentState();
}

class _ModeSegmentState extends State<_ModeSegment> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    final Color bg = widget.selected ? tokens.bgSurface : tokens.bgHover;
    final Color iconColor = widget.disabled
        ? tokens.textMuted
        : (widget.selected
            ? tokens.accentPrimary
            : (_hovered ? tokens.textPrimary : tokens.textSecondary));
    final Color textColor = widget.disabled
        ? tokens.textMuted
        : (widget.selected
            ? tokens.textPrimary
            : (_hovered ? tokens.textPrimary : tokens.textSecondary));

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: widget.disabled
            ? SystemMouseCursors.forbidden
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            height: 20,
            padding: EdgeInsets.symmetric(horizontal: widget.showLabel ? 6.5 : 5.5),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(color: widget.selected ? tokens.borderSubtle : bg, width: tokens.borderWidth),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(widget.icon, size: 12.5, color: iconColor),
                if (widget.showLabel) ...<Widget>[
                  const SizedBox(width: 3),
                  Text(
                    widget.label,
                    style: baseLabel.copyWith(
                      fontSize: 10.5,
                      fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
