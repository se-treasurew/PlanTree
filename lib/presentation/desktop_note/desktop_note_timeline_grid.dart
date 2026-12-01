import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import '../../domain/services/timeline_layout_service.dart';

/// Refined, low-noise `00:00–24:00` grid painter tailored for the compact
/// Desktop Note window.
class DesktopNoteTimelineGridPainter extends CustomPainter {
  const DesktopNoteTimelineGridPainter({
    required this.tokens,
    required this.labelStyle,
    required this.pixelsPerMinute,
    required this.labelWidth,
    required this.rightPadding,
    required this.verticalPadding,
  });

  final AppTokens tokens;
  final TextStyle labelStyle;
  final double pixelsPerMinute;
  final double labelWidth;
  final double rightPadding;
  final double verticalPadding;

  @override
  void paint(Canvas canvas, Size size) {
    const TimelineLayoutService layout = TimelineLayoutService();
    final int labelStep = layout.hourLabelStep(pixelsPerMinute);
    final bool showHalfHour = layout.shouldShowHalfHourLines(pixelsPerMinute);
    final Paint hourPaint = Paint()
      ..color = tokens.borderSubtle.withValues(alpha: 0.72)
      ..strokeWidth = tokens.borderWidth;
    final Paint minorHourPaint = Paint()
      ..color = tokens.borderSubtle.withValues(alpha: 0.28)
      ..strokeWidth = tokens.borderWidth;
    final Paint halfHourPaint = Paint()
      ..color = tokens.borderSubtle.withValues(alpha: 0.28)
      ..strokeWidth = tokens.borderWidth;

    final TextStyle tabularLabel = AppTheme.tabular(
      labelStyle.copyWith(
        color: tokens.textMuted,
        fontSize: 10.5,
        fontWeight: FontWeight.w400,
      ),
    );
    final double lineEndX = (size.width - rightPadding).clamp(labelWidth, size.width);

    for (int hour = 0; hour <= 24; hour++) {
      final int minute = hour * 60;
      final double y = verticalPadding + (minute * pixelsPerMinute);
      final bool isMajorHour = hour % labelStep == 0 || hour == 24;

      canvas.drawLine(
        Offset(labelWidth, y),
        Offset(lineEndX, y),
        isMajorHour ? hourPaint : minorHourPaint,
      );

      if (isMajorHour) {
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
      }

      if (hour < 24 && showHalfHour) {
        final double halfY = y + (30 * pixelsPerMinute);
        canvas.drawLine(
          Offset(labelWidth, halfY),
          Offset(lineEndX, halfY),
          halfHourPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant DesktopNoteTimelineGridPainter oldDelegate) {
    return oldDelegate.tokens != tokens ||
        oldDelegate.pixelsPerMinute != pixelsPerMinute ||
        oldDelegate.labelWidth != labelWidth ||
        oldDelegate.rightPadding != rightPadding ||
        oldDelegate.verticalPadding != verticalPadding;
  }
}

/// Indigo live current-time line with a crisp `HH:mm` pill in the left gutter.
class DesktopNoteCurrentTimeLine extends StatelessWidget {
  const DesktopNoteCurrentTimeLine({
    super.key,
    required this.localNow,
    required this.labelWidth,
    required this.rightPadding,
    required this.verticalPadding,
    required this.pixelsPerMinute,
    required this.layoutService,
  });

  final DateTime localNow;
  final double labelWidth;
  final double rightPadding;
  final double verticalPadding;
  final double pixelsPerMinute;
  final TimelineLayoutService layoutService;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    final int nowMinute = (localNow.hour * 60) + localNow.minute;
    final double y = verticalPadding +
        layoutService.offsetYFromMinute(
          nowMinute,
          pixelsPerMinute: pixelsPerMinute,
        );

    return Positioned(
      left: 4,
      right: rightPadding,
      top: y - 7.5,
      height: 15,
      child: IgnorePointer(
        child: Row(
          children: <Widget>[
            Container(
              width: labelWidth - 8,
              height: 15,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tokens.accentPrimary,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
              ),
              child: Text(
                MinuteUtils.formatMinuteOfDay(nowMinute),
                style: AppTheme.tabular(
                  baseLabel.copyWith(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                    color: tokens.bgSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Container(height: 1.5, color: tokens.accentPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Whisper-soft 30-minute hover cue revealing `+ HH:mm` on empty timeline slots.
class DesktopNoteHoverSlotOverlay extends StatelessWidget {
  const DesktopNoteHoverSlotOverlay({
    super.key,
    required this.range,
    required this.trackWidth,
    required this.labelWidth,
    required this.verticalPadding,
    required this.pixelsPerMinute,
    required this.layoutService,
  });

  final TimelineSlotRange range;
  final double trackWidth;
  final double labelWidth;
  final double verticalPadding;
  final double pixelsPerMinute;
  final TimelineLayoutService layoutService;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextStyle baseLabel =
        Theme.of(context).textTheme.labelSmall ?? const TextStyle();
    final double top = verticalPadding +
        layoutService.offsetYFromMinute(
          range.startMinute,
          pixelsPerMinute: pixelsPerMinute,
        );
    final double height =
        (range.durationMinutes * pixelsPerMinute).clamp(18.0, 1440.0);

    return Positioned(
      left: labelWidth,
      top: top,
      width: trackWidth,
      height: height,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          alignment: Alignment.centerRight,
          decoration: BoxDecoration(
            color: tokens.bgHover.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          child: Text(
            '+ ${MinuteUtils.formatMinuteOfDay(range.startMinute)}',
            style: AppTheme.tabular(
              baseLabel.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: tokens.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
