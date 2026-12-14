part of 'settings_section_card.dart';

/// Crisp ripple-free boolean toggle row for Linear Settings panels.
class SettingsToggleRow extends StatefulWidget {
  const SettingsToggleRow({
    super.key,
    required this.label,
    required this.description,
    required this.value,
    required this.onChanged,
    this.disabled = false,
    this.disabledHint,
  });

  final String label;
  final String description;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool disabled;
  final String? disabledHint;

  @override
  State<SettingsToggleRow> createState() => _SettingsToggleRowState();
}

class _SettingsToggleRowState extends State<SettingsToggleRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool interactive = !widget.disabled && widget.onChanged != null;
    final bool showHint = widget.disabled && widget.disabledHint != null;
    final touch = SettingsLayout.isTouch(context);
    final pill = _LinearSwitchPill(
      value: widget.value,
      disabled: !interactive,
      touch: touch,
    );
    return Semantics(
      toggled: widget.value,
      enabled: interactive,
      child: MouseRegion(
        cursor: interactive
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: interactive ? () => widget.onChanged!(!widget.value) : null,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            color: (_hovered && interactive)
                ? tokens.bgHover
                : tokens.bgSurface,
            child: SettingsActionRow(
              label: widget.label,
              description: showHint ? widget.disabledHint : widget.description,
              accentDescription: showHint,
              mutedLabel: widget.disabled,
              inlineControl: true,
              trailing: touch
                  ? SizedBox.square(
                      dimension: tokens.touchTargetMin,
                      child: Center(child: pill),
                    )
                  : pill,
            ),
          ),
        ),
      ),
    );
  }
}

class _LinearSwitchPill extends StatelessWidget {
  const _LinearSwitchPill({
    required this.value,
    required this.disabled,
    required this.touch,
  });
  final bool touch;
  final bool value;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final double thumb = touch ? 18 : 14;
    return AnimatedContainer(
      duration: tokens.hoverDuration,
      width: touch ? 40 : 34,
      height: touch ? 22 : 18,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: (!disabled && value)
            ? tokens.accentPrimary
            : tokens.borderStrong,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
      ),
      child: AnimatedAlign(
        duration: tokens.hoverDuration,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: thumb,
          height: thumb,
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
        ),
      ),
    );
  }
}
