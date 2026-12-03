import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Shared typography and Linear Crisp Light ThemeData for PlanTree.
abstract final class AppTheme {
  static const String primaryFontFamily = 'Segoe UI';
  static const List<String> fontFamilyFallback = <String>[
    'Microsoft YaHei UI',
    'PingFang SC',
    'Noto Sans CJK SC',
    'sans-serif',
  ];

  static TextStyle tabular(TextStyle base) {
    return base.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  static ThemeData crispLight() {
    const AppTokens tokens = AppTokens.crispLight;

    final ColorScheme colorScheme = ColorScheme.light(
      primary: tokens.accentPrimary,
      onPrimary: tokens.bgSurface,
      secondary: tokens.accentPrimary,
      onSecondary: tokens.bgSurface,
      surface: tokens.bgSurface,
      onSurface: tokens.textPrimary,
      error: tokens.semanticOverdue,
      onError: tokens.bgSurface,
      outline: tokens.borderSubtle,
      outlineVariant: tokens.borderStrong,
    );

    final TextTheme textTheme = TextTheme(
      titleLarge: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        height: 1.35,
        letterSpacing: -0.1,
        color: tokens.textPrimary,
        fontFamily: primaryFontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      titleSmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: 0.4,
        color: tokens.textSecondary,
        fontFamily: primaryFontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      bodyLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: tokens.textPrimary,
        fontFamily: primaryFontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      bodyMedium: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: tokens.textPrimary,
        fontFamily: primaryFontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: tokens.textSecondary,
        fontFamily: primaryFontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: tokens.textSecondary,
        fontFamily: primaryFontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
      labelSmall: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        height: 1.25,
        color: tokens.textSecondary,
        fontFamily: primaryFontFamily,
        fontFamilyFallback: fontFamilyFallback,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      fontFamily: primaryFontFamily,
      fontFamilyFallback: fontFamilyFallback,
      scaffoldBackgroundColor: tokens.bgSurface,
      canvasColor: tokens.bgCanvas,
      dividerColor: tokens.borderSubtle,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: tokens.borderSubtle,
        thickness: tokens.borderWidth,
        space: tokens.borderWidth,
      ),
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        backgroundColor: tokens.bgSurface,
        foregroundColor: tokens.textPrimary,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        color: tokens.bgSurface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        backgroundColor: tokens.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusLg),
          side: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        disabledElevation: 0,
        backgroundColor: tokens.accentPrimary,
        foregroundColor: tokens.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space2,
          vertical: tokens.space1,
        ),
        decoration: BoxDecoration(
          color: tokens.textPrimary,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
        ),
        textStyle: textTheme.labelSmall?.copyWith(color: tokens.bgSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: tokens.bgSurface,
        contentPadding: EdgeInsets.symmetric(
          horizontal: tokens.space3,
          vertical: tokens.space2,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          borderSide: BorderSide(
            color: tokens.borderStrong,
            width: tokens.borderWidth,
          ),
        ),
      ),
      extensions: const <ThemeExtension<dynamic>>[tokens],
    );
  }
}
