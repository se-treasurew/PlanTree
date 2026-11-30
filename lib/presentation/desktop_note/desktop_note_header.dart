import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../shell/brand_mark.dart';

/// Seamless 32px draggable top chrome band of the unified Desktop Note header.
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
    final TextStyle baseLabel = textTheme.labelSmall ?? const TextStyle();
    final bool allDone = snapshot.activeTotalCount > 0 &&
        snapshot.doneCount == snapshot.activeTotalCount;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AnimatedContainer(
          duration: tokens.hoverDuration,
          height: 2,
          color: snapshot.alwaysOnTop ? tokens.accentPrimary : tokens.bgCanvas,
        ),
        Container(
          height: 30,
          padding: const EdgeInsets.fromLTRB(12, 2, 8, 0),
          color: tokens.bgCanvas,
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
                      height: 28,
                      child: Row(
                        children: <Widget>[
                          const PlanTreeBrandMark(size: 14),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'PlanTree',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: baseLabel.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Text(
                              '·',
                              style: baseLabel.copyWith(
                                fontSize: 11,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                          Text(
                            '${snapshot.doneCount}/${snapshot.activeTotalCount}',
                            key: const ValueKey<String>('note_count_badge'),
                            style: AppTheme.tabular(
                              baseLabel.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: allDone
                                    ? tokens.semanticDone
                                    : tokens.textMuted,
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
                tooltip: '在 PlanTree 主面板查看当日',
                onTap: onOpenMainPanel,
              ),
              const SizedBox(width: 2),
              _HeaderIconButton(
                key: const ValueKey<String>('note_close_button'),
                icon: Icons.close_rounded,
                tooltip: '关闭桌面便笺（保留主程序与托盘）',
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
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Icon(widget.icon, size: 13.5, color: fg),
          ),
        ),
      ),
    );
  }
}
