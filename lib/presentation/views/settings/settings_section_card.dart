import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';

/// Linear-style grouped settings section: crisp eyebrow header above a flat
/// white `1px`-bordered `8px`-radius card with automatic `1px` inset dividers.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({
    super.key,
    required this.title,
    this.trailing,
    required this.children,
  });

  final String title;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(tokens.space1, 0, tokens.space1, tokens.space2),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.space3,
            runSpacing: tokens.space1,
            children: <Widget>[
              Text(
                title,
                style: textTheme.titleSmall?.copyWith(
                  color: tokens.textSecondary,
                  letterSpacing: 0.4,
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            border: Border.all(color: tokens.borderSubtle, width: tokens.borderWidth),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusLg - 1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < children.length; i++) ...<Widget>[
                  children[i],
                  if (i < children.length - 1)
                    Divider(
                      height: tokens.borderWidth,
                      thickness: tokens.borderWidth,
                      indent: tokens.space4,
                      endIndent: tokens.space4,
                      color: tokens.borderSubtle,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Uniform Linear settings row (left: title + concise subtitle; right: control)
/// that gracefully wraps control onto a second line on narrow viewports or
/// large text scales so zero overflow ever occurs.
class SettingsActionRow extends StatelessWidget {
  const SettingsActionRow({
    super.key,
    required this.label,
    this.description,
    this.accentDescription = false,
    this.mutedLabel = false,
    required this.trailing,
    this.footer,
  });

  final String label;
  final String? description;
  final bool accentDescription;
  final bool mutedLabel;
  final Widget trailing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Widget labelBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
            color: mutedLabel ? tokens.textSecondary : tokens.textPrimary,
          ),
        ),
        if (description != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            description!,
            style: textTheme.labelSmall?.copyWith(
              color:
                  accentDescription ? tokens.accentPrimary : tokens.textSecondary,
            ),
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space4,
        vertical: tokens.space3,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool stack = constraints.maxWidth < 460 ||
              MediaQuery.textScalerOf(context).scale(1.0) >= 1.5;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (stack) ...<Widget>[
                labelBlock,
                SizedBox(height: tokens.space2),
                Align(alignment: Alignment.centerLeft, child: trailing),
              ] else
                Row(
                  children: <Widget>[
                    Expanded(child: labelBlock),
                    SizedBox(width: tokens.space4),
                    trailing,
                  ],
                ),
              if (footer != null) ...<Widget>[
                SizedBox(height: tokens.space2),
                footer!,
              ],
            ],
          );
        },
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
    final bool interactive = !widget.disabled && widget.onChanged != null;
    final bool showHint = widget.disabled && widget.disabledHint != null;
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
          color: (_hovered && interactive) ? tokens.bgHover : tokens.bgSurface,
          child: SettingsActionRow(
            label: widget.label,
            description: showHint ? widget.disabledHint : widget.description,
            accentDescription: showHint,
            mutedLabel: widget.disabled,
            trailing: _LinearSwitchPill(value: widget.value, disabled: widget.disabled),
          ),
        ),
      ),
    );
  }
}

class _LinearSwitchPill extends StatelessWidget {
  const _LinearSwitchPill({required this.value, required this.disabled});
  final bool value;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return AnimatedContainer(
      duration: tokens.hoverDuration,
      width: 34,
      height: 18,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: (!disabled && value) ? tokens.accentPrimary : tokens.borderStrong,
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
