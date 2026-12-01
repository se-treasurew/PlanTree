import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Restrained Linear-style navigation icon button with 110ms hover transition
/// and zero Material splash.
class NavRailItem extends StatefulWidget {
  const NavRailItem({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.showBadgeDot = false,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final bool showBadgeDot;

  @override
  State<NavRailItem> createState() => _NavRailItemState();
}

class _NavRailItemState extends State<NavRailItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color background = widget.selected
        ? tokens.bgSelected
        : (_hovered ? tokens.bgHover : tokens.bgCanvas);
    final Color foreground =
        widget.selected ? tokens.accentPrimary : tokens.textSecondary;

    return Tooltip(
      message: widget.tooltip,
      preferBelow: true,
      verticalOffset: 26,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Semantics(
            button: true,
            selected: widget.selected,
            label: widget.tooltip,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnimatedContainer(
                duration: tokens.hoverDuration,
                curve: Curves.easeOut,
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: widget.selected
                      ? Border.all(
                          color: tokens.borderSubtle,
                          width: tokens.borderWidth,
                        )
                      : null,
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(widget.icon, size: 18, color: foreground),
                          const SizedBox(height: 2),
                          Text(
                            widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  fontSize: 10.5,
                                  fontWeight: widget.selected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: foreground,
                                ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.showBadgeDot)
                      Positioned(
                        top: 5,
                        right: 6,
                        child: Container(
                          key: const ValueKey<String>('nav_update_badge_dot'),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: tokens.accentPrimary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
