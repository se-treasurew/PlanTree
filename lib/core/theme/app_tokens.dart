import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../domain/models/task_color.dart';

/// PlanTree Linear Crisp Light design tokens.
///
/// Widgets must read colors, radii, borders, and spacing from this extension
/// rather than hardcoding color literals or Material defaults.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSunken,
    required this.bgHover,
    required this.bgSelected,
    required this.borderSubtle,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accentPrimary,
    required this.semanticOverdue,
    required this.semanticOverdueBg,
    required this.semanticDone,
    required this.radiusSm,
    required this.radiusMd,
    required this.radiusLg,
    required this.borderWidth,
    required this.space1,
    required this.space2,
    required this.space3,
    required this.space4,
    required this.space6,
    required this.hoverDuration,
    required this.motionFast,
    required this.motionNormal,
    required this.touchTargetMin,
  });

  static const AppTokens crispLight = AppTokens(
    bgCanvas: Color(0xFFF9FAFB),
    bgSurface: Color(0xFFFFFFFF),
    bgSunken: Color(0xFFF1F3F5),
    bgHover: Color(0xFFF3F4F6),
    bgSelected: Color(0xFFEEF2FF),
    borderSubtle: Color(0xFFE5E7EB),
    borderStrong: Color(0xFFD1D5DB),
    textPrimary: Color(0xFF111827),
    textSecondary: Color(0xFF6B7280),
    textMuted: Color(0xFF9CA3AF),
    accentPrimary: Color(0xFF4F46E5),
    semanticOverdue: Color(0xFFDC2626),
    semanticOverdueBg: Color(0xFFFEF2F2),
    semanticDone: Color(0xFF16A34A),
    radiusSm: 4.0,
    radiusMd: 6.0,
    radiusLg: 8.0,
    borderWidth: 1.0,
    space1: 4.0,
    space2: 8.0,
    space3: 12.0,
    space4: 16.0,
    space6: 24.0,
    hoverDuration: Duration(milliseconds: 110),
    motionFast: Duration(milliseconds: 140),
    motionNormal: Duration(milliseconds: 220),
    touchTargetMin: 48.0,
  );

  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSunken;
  final Color bgHover;
  final Color bgSelected;
  final Color borderSubtle;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accentPrimary;
  final Color semanticOverdue;
  final Color semanticOverdueBg;
  final Color semanticDone;

  /// Task labels use their own palette so status colors retain their meaning.
  Color taskColor(TaskColor color) => switch (color) {
    TaskColor.red => const Color(0xFFB63A4E),
    TaskColor.orange => const Color(0xFFB95D23),
    TaskColor.yellow => const Color(0xFF9B740D),
    TaskColor.green => const Color(0xFF358151),
    TaskColor.blue => const Color(0xFF3569B7),
    TaskColor.purple => const Color(0xFF7950B0),
  };

  /// Badges and checkboxes (4px).
  final double radiusSm;

  /// Buttons, list rows, and timeline blocks (6px).
  final double radiusMd;

  /// Dialogs and drawers (8px).
  final double radiusLg;

  /// Crisp hairline border width (1px).
  final double borderWidth;

  final double space1;
  final double space2;
  final double space3;
  final double space4;
  final double space6;
  final Duration hoverDuration;

  /// Short UI transitions such as swipe rebound and mode fades.
  final Duration motionFast;

  /// Directional page transitions after a granularity switch.
  final Duration motionNormal;

  /// Minimum touch hit target on touch-first platforms.
  final double touchTargetMin;

  @override
  AppTokens copyWith({
    Color? bgCanvas,
    Color? bgSurface,
    Color? bgSunken,
    Color? bgHover,
    Color? bgSelected,
    Color? borderSubtle,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accentPrimary,
    Color? semanticOverdue,
    Color? semanticOverdueBg,
    Color? semanticDone,
    double? radiusSm,
    double? radiusMd,
    double? radiusLg,
    double? borderWidth,
    double? space1,
    double? space2,
    double? space3,
    double? space4,
    double? space6,
    Duration? hoverDuration,
    Duration? motionFast,
    Duration? motionNormal,
    double? touchTargetMin,
  }) {
    return AppTokens(
      bgCanvas: bgCanvas ?? this.bgCanvas,
      bgSurface: bgSurface ?? this.bgSurface,
      bgSunken: bgSunken ?? this.bgSunken,
      bgHover: bgHover ?? this.bgHover,
      bgSelected: bgSelected ?? this.bgSelected,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      semanticOverdue: semanticOverdue ?? this.semanticOverdue,
      semanticOverdueBg: semanticOverdueBg ?? this.semanticOverdueBg,
      semanticDone: semanticDone ?? this.semanticDone,
      radiusSm: radiusSm ?? this.radiusSm,
      radiusMd: radiusMd ?? this.radiusMd,
      radiusLg: radiusLg ?? this.radiusLg,
      borderWidth: borderWidth ?? this.borderWidth,
      space1: space1 ?? this.space1,
      space2: space2 ?? this.space2,
      space3: space3 ?? this.space3,
      space4: space4 ?? this.space4,
      space6: space6 ?? this.space6,
      hoverDuration: hoverDuration ?? this.hoverDuration,
      motionFast: motionFast ?? this.motionFast,
      motionNormal: motionNormal ?? this.motionNormal,
      touchTargetMin: touchTargetMin ?? this.touchTargetMin,
    );
  }

  @override
  AppTokens lerp(covariant ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) {
      return this;
    }
    return AppTokens(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t) ?? bgCanvas,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t) ?? bgSurface,
      bgSunken: Color.lerp(bgSunken, other.bgSunken, t) ?? bgSunken,
      bgHover: Color.lerp(bgHover, other.bgHover, t) ?? bgHover,
      bgSelected: Color.lerp(bgSelected, other.bgSelected, t) ?? bgSelected,
      borderSubtle:
          Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
      borderStrong:
          Color.lerp(borderStrong, other.borderStrong, t) ?? borderStrong,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      accentPrimary:
          Color.lerp(accentPrimary, other.accentPrimary, t) ?? accentPrimary,
      semanticOverdue:
          Color.lerp(semanticOverdue, other.semanticOverdue, t) ??
          semanticOverdue,
      semanticOverdueBg:
          Color.lerp(semanticOverdueBg, other.semanticOverdueBg, t) ??
          semanticOverdueBg,
      semanticDone:
          Color.lerp(semanticDone, other.semanticDone, t) ?? semanticDone,
      radiusSm: lerpDouble(radiusSm, other.radiusSm, t) ?? radiusSm,
      radiusMd: lerpDouble(radiusMd, other.radiusMd, t) ?? radiusMd,
      radiusLg: lerpDouble(radiusLg, other.radiusLg, t) ?? radiusLg,
      borderWidth: lerpDouble(borderWidth, other.borderWidth, t) ?? borderWidth,
      space1: lerpDouble(space1, other.space1, t) ?? space1,
      space2: lerpDouble(space2, other.space2, t) ?? space2,
      space3: lerpDouble(space3, other.space3, t) ?? space3,
      space4: lerpDouble(space4, other.space4, t) ?? space4,
      space6: lerpDouble(space6, other.space6, t) ?? space6,
      hoverDuration: t < 0.5 ? hoverDuration : other.hoverDuration,
      motionFast: t < 0.5 ? motionFast : other.motionFast,
      motionNormal: t < 0.5 ? motionNormal : other.motionNormal,
      touchTargetMin:
          lerpDouble(touchTargetMin, other.touchTargetMin, t) ?? touchTargetMin,
    );
  }
}

extension AppTokensContext on BuildContext {
  AppTokens get tokens => Theme.of(this).extension<AppTokens>()!;
}
