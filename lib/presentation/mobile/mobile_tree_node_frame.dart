import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Both the painted overview and the interactive cards use the same cues.
/// A folded branch keeps its outline even when focus moves elsewhere.
({Color fill, Color border, double width}) mobileTreeNodeFrame(
  AppTokens tokens, {
  required bool focused,
  required bool collapsed,
  required bool hovered,
  required bool eligible,
  required bool overview,
}) => (
  fill: hovered || focused ? tokens.bgSelected : tokens.bgSurface,
  border: hovered || focused || collapsed
      ? tokens.accentPrimary
      : eligible
      ? tokens.accentPrimary.withValues(alpha: 0.65)
      : overview
      ? tokens.borderStrong
      : tokens.borderSubtle,
  width: hovered ? tokens.borderWidth * 2 : tokens.borderWidth,
);
