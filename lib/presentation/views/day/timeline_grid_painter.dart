import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/minute_utils.dart';

/// Paints crisp `00:00–24:00` hour grid lines, half-hour hairlines, and
/// tabular-figure hour labels for [DayTimelinePane].
class TimelineGridPainter extends CustomPainter {
  const TimelineGridPainter({
    required this.tokens,
    required this.labelStyle,
    required this.pixelsPerMinute,
    required this.labelWidth,
    required this.verticalPadding,
  });

  final AppTokens tokens;
  final TextStyle labelStyle;
  final double pixelsPerMinute;
  final double labelWidth;
  final double verticalPadding;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint hourPaint = Paint()
      ..color = tokens.borderSubtle
      ..strokeWidth = tokens.borderWidth;

    final Paint halfHourPaint = Paint()
      ..color = tokens.borderSubtle.withValues(alpha: 0.45)
      ..strokeWidth = tokens.borderWidth;

    final TextStyle tabularLabel = AppTheme.tabular(
      labelStyle.copyWith(color: tokens.textSecondary, fontSize: 11),
    );

    for (int hour = 0; hour <= 24; hour++) {
      final int minute = hour * 60;
      final double y = verticalPadding + (minute * pixelsPerMinute);

      canvas.drawLine(
        Offset(labelWidth, y),
        Offset(size.width, y),
        hourPaint,
      );

      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: MinuteUtils.formatMinuteOfDay(minute),
          style: tabularLabel,
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      tp.paint(
        canvas,
        Offset(labelWidth - tp.width - 8, y - (tp.height / 2)),
      );

      if (hour < 24 && pixelsPerMinute >= 0.6) {
        final double halfY = y + (30 * pixelsPerMinute);
        canvas.drawLine(
          Offset(labelWidth, halfY),
          Offset(size.width, halfY),
          halfHourPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant TimelineGridPainter oldDelegate) {
    return oldDelegate.tokens != tokens ||
        oldDelegate.pixelsPerMinute != pixelsPerMinute ||
        oldDelegate.labelWidth != labelWidth ||
        oldDelegate.verticalPadding != verticalPadding;
  }
}
