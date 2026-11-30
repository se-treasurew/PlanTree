import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';

/// Single option rendered inside [SettingsSegmentedControl].
class SettingsSegmentOption<T> {
  const SettingsSegmentOption({
    required this.value,
    required this.label,
    this.key,
  });

  final T value;
  final String label;
  final Key? key;
}

/// Crisp Linear Crisp Light segmented selector (`bgCanvas` track, active
/// `bgSurface` pill with `1px borderSubtle`, zero Material splash/elevation).
/// Wraps gracefully at narrow widths or scaled fonts.
class SettingsSegmentedControl<T> extends StatelessWidget {
  const SettingsSegmentedControl({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.semanticLabel,
  });

  final T value;
  final List<SettingsSegmentOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;

    return Semantics(
      label: semanticLabel,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: tokens.bgCanvas,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          children: <Widget>[
            for (final SettingsSegmentOption<T> option in options)
              _SegmentButton<T>(
                key: option.key,
                label: option.label,
                selected: option.value == value,
                onTap: () {
                  if (option.value != value) {
                    onChanged(option.value);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton<T> extends StatefulWidget {
  const _SegmentButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SegmentButton<T>> createState() => _SegmentButtonState<T>();
}

class _SegmentButtonState<T> extends State<_SegmentButton<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final Color bg = widget.selected
        ? tokens.bgSurface
        : (_hovered ? tokens.bgHover : tokens.bgCanvas);

    return Semantics(
      selected: widget.selected,
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: tokens.hoverDuration,
            padding: EdgeInsets.symmetric(
              horizontal: tokens.space2 + 2,
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(
                color: widget.selected ? tokens.borderSubtle : bg,
                width: tokens.borderWidth,
              ),
            ),
            child: Text(
              widget.label,
              style: textTheme.bodySmall?.copyWith(
                fontWeight:
                    widget.selected ? FontWeight.w600 : FontWeight.w500,
                color: widget.selected
                    ? tokens.textPrimary
                    : tokens.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
