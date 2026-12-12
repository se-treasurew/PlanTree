import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// A single choice in a touch-sized calendar or display mode selector.
class MobileSegment extends StatelessWidget {
  const MobileSegment({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Semantics(
      selected: selected,
      child: TextButton(
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.standard,
          minimumSize: Size.square(tokens.touchTargetMin),
          padding: EdgeInsets.symmetric(horizontal: tokens.space3),
          textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
          backgroundColor: selected ? tokens.bgSelected : tokens.bgHover,
          foregroundColor: selected
              ? tokens.accentPrimary
              : tokens.textSecondary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          side: selected
              ? BorderSide(
                  color: tokens.accentPrimary.withValues(alpha: 0.3),
                  width: tokens.borderWidth,
                )
              : BorderSide.none,
        ),
        onPressed: onPressed,
        child: Text(label, maxLines: 1, softWrap: false),
      ),
    );
  }
}
