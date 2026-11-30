import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/core/theme/app_tokens.dart';

void main() {
  group('AppTheme.crispLight', () {
    final ThemeData theme = AppTheme.crispLight();
    final AppTokens? tokens = theme.extension<AppTokens>();

    test('registers Crisp Light AppTokens with exact hex palette and radii', () {
      expect(tokens, isNotNull);
      expect(tokens!.bgCanvas, const Color(0xFFF9FAFB));
      expect(tokens.bgSurface, const Color(0xFFFFFFFF));
      expect(tokens.bgHover, const Color(0xFFF3F4F6));
      expect(tokens.bgSelected, const Color(0xFFEEF2FF));
      expect(tokens.borderSubtle, const Color(0xFFE5E7EB));
      expect(tokens.borderStrong, const Color(0xFFD1D5DB));
      expect(tokens.textPrimary, const Color(0xFF111827));
      expect(tokens.textSecondary, const Color(0xFF6B7280));
      expect(tokens.textMuted, const Color(0xFF9CA3AF));
      expect(tokens.accentPrimary, const Color(0xFF4F46E5));
      expect(tokens.semanticOverdue, const Color(0xFFDC2626));
      expect(tokens.semanticOverdueBg, const Color(0xFFFEF2F2));
      expect(tokens.semanticDone, const Color(0xFF16A34A));

      expect(tokens.radiusSm, 4.0);
      expect(tokens.radiusMd, 6.0);
      expect(tokens.radiusLg, 8.0);
      expect(tokens.borderWidth, 1.0);
    });

    test('disables Material splash and enforces zero elevation', () {
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.highlightColor, Colors.transparent);
      expect(theme.hoverColor, Colors.transparent);

      expect(theme.cardTheme.elevation, 0);
      expect(theme.appBarTheme.elevation, 0);
      expect(theme.dialogTheme.elevation, 0);
      expect(theme.floatingActionButtonTheme.elevation, 0);
    });

    test('configures Windows CJK font fallback stack and tabular figures', () {
      expect(theme.textTheme.titleLarge?.fontFamily, 'Segoe UI');
      expect(
        theme.textTheme.titleLarge?.fontFamilyFallback,
        contains('Microsoft YaHei UI'),
      );

      final TextStyle tabular = AppTheme.tabular(theme.textTheme.bodySmall!);
      expect(
        tabular.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });
  });
}
