import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../shell/brand_mark.dart';

/// Compact 42px draggable Linear header for the Desktop Today Note window.
class DesktopNoteHeader extends StatelessWidget {
  const DesktopNoteHeader({
    super.key,
    required this.snapshot,
    required this.onStartDrag,
    required this.onToggleAlwaysOnTop,
    required this.onToggleLocked,
    required this.onCycleOpacity,
    required this.onOpenMainPanel,
    required this.onCloseNote,
  });

  final DesktopNoteSnapshot snapshot;
  final VoidCallback onStartDrag;
  final VoidCallback onToggleAlwaysOnTop;
  final VoidCallback onToggleLocked;
  final VoidCallback onCycleOpacity;
  final VoidCallback onOpenMainPanel;
  final VoidCallback onCloseNote;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AnimatedContainer(
          duration: tokens.hoverDuration,
          height: 2,
          color:
              snapshot.alwaysOnTop ? tokens.accentPrimary : tokens.bgCanvas,
        ),
        Container(
          height: 40,
          padding: EdgeInsets.symmetric(horizontal: tokens.space2 + 2),
          decoration: BoxDecoration(
            color: tokens.bgCanvas,
            border: Border(
              bottom: BorderSide(
                color: tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (PointerDownEvent event) {
                    if (event.buttons == kPrimaryButton && !snapshot.locked) {
                      onStartDrag();
                    }
                  },
                  child: MouseRegion(
                    cursor: snapshot.locked
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.grab,
                    child: SizedBox(
                      height: 40,
                      child: Row(
                        children: <Widget>[
                          const PlanTreeBrandMark(size: 16),
                          SizedBox(width: tokens.space2),
                          Flexible(
                            child: Text(
                              snapshot.dateLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.tabular(
                                (textTheme.titleMedium ?? const TextStyle())
                                    .copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          if (snapshot.weekdayLabel.isNotEmpty) ...<Widget>[
                            SizedBox(width: tokens.space1),
                            Text(
                              snapshot.weekdayLabel,
                              style: textTheme.labelSmall?.copyWith(
                                color: tokens.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          SizedBox(width: tokens.space2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.bgSurface,
                              borderRadius: BorderRadius.circular(
                                tokens.radiusSm,
                              ),
                              border: Border.all(
                                color: tokens.borderSubtle,
                                width: tokens.borderWidth,
                              ),
                            ),
                            child: Text(
                              '${snapshot.doneCount}/${snapshot.activeTotalCount}',
                              key: const ValueKey<String>('note_count_badge'),
                              style: AppTheme.tabular(
                                (textTheme.labelSmall ?? const TextStyle())
                                    .copyWith(
                                  fontSize: 11,
                                  color: tokens.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _HeaderIconButton(
                key: const ValueKey<String>('note_pin_toggle'),
                icon: snapshot.alwaysOnTop
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                active: snapshot.alwaysOnTop,
                tooltip: snapshot.alwaysOnTop
                    ? '悬浮置顶中（点击固定到桌面底层）'
                    : '固定在桌面底层（点击切为悬浮置顶）',
                onTap: onToggleAlwaysOnTop,
              ),
              const SizedBox(width: 2),
              _HeaderIconButton(
                key: const ValueKey<String>('note_lock_toggle'),
                icon: snapshot.locked
                    ? Icons.lock_rounded
                    : Icons.lock_open_outlined,
                active: snapshot.locked,
                tooltip: snapshot.locked ? '位置已锁定（点击解锁）' : '锁定位置与大小',
                onTap: onToggleLocked,
              ),
              const SizedBox(width: 2),
              _HeaderIconButton(
                key: const ValueKey<String>('note_opacity_cycle'),
                icon: Icons.opacity_outlined,
                active: snapshot.opacityPercent < 100,
                tooltip: '透明度 ${snapshot.opacityPercent}%（点击切换）',
                onTap: onCycleOpacity,
              ),
              const SizedBox(width: 2),
              _HeaderIconButton(
                key: const ValueKey<String>('note_open_main'),
                icon: Icons.open_in_new_rounded,
                tooltip: '打开 PlanTree 主面板',
                onTap: onOpenMainPanel,
              ),
              const SizedBox(width: 2),
              _HeaderIconButton(
                key: const ValueKey<String>('note_close_button'),
                icon: Icons.close_rounded,
                tooltip: '隐藏桌面便笺（保留后台与托盘）',
                onTap: onCloseNote,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeaderIconButton extends StatefulWidget {
  const _HeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color bg = widget.active
        ? tokens.bgSelected
        : (_hovered ? tokens.bgHover : tokens.bgCanvas);
    final Color fg = widget.active
        ? tokens.accentPrimary
        : (_hovered ? tokens.textPrimary : tokens.textSecondary);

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
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Icon(widget.icon, size: 14, color: fg),
          ),
        ),
      ),
    );
  }
}
