import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';

/// Flat Linear-styled settings section card with 1px subtle border.
class SettingsSectionCard extends StatelessWidget {
  const SettingsSectionCard({
    super.key,
    required this.title,
    required this.description,
    required this.child,
  });

  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.all(tokens.space4),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(
          color: tokens.borderSubtle,
          width: tokens.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: textTheme.titleSmall),
          SizedBox(height: tokens.space1),
          Text(
            description,
            style: textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
          ),
          SizedBox(height: tokens.space3),
          child,
        ],
      ),
    );
  }
}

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
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool interactive = !widget.disabled && widget.onChanged != null;

    return MouseRegion(
      cursor:
          interactive ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: interactive ? () => widget.onChanged!(!widget.value) : null,
        child: AnimatedContainer(
          duration: tokens.hoverDuration,
          padding: EdgeInsets.symmetric(
            horizontal: tokens.space2,
            vertical: tokens.space2,
          ),
          decoration: BoxDecoration(
            color: (_hovered && interactive) ? tokens.bgHover : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.label,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: widget.disabled
                            ? tokens.textSecondary
                            : tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.disabled && widget.disabledHint != null
                          ? widget.disabledHint!
                          : widget.description,
                      style: textTheme.labelSmall?.copyWith(
                        color: widget.disabled && widget.disabledHint != null
                            ? tokens.accentPrimary
                            : tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: tokens.space3),
              _LinearSwitchPill(
                value: widget.value,
                disabled: widget.disabled,
              ),
            ],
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
  });

  final bool value;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color trackColor = disabled
        ? tokens.borderStrong
        : (value ? tokens.accentPrimary : tokens.borderStrong);

    return AnimatedContainer(
      duration: tokens.hoverDuration,
      width: 34,
      height: 18,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
      ),
      child: AnimatedAlign(
        duration: tokens.hoverDuration,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
        ),
      ),
    );
  }
}
