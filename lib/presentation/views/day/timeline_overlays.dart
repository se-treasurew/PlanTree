import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/services/timeline_layout_service.dart';
import '../../widgets/period_formatters.dart';

/// Top 36px header strip for [DayTimelinePane].
class TimelinePaneHeader extends StatelessWidget {
  const TimelinePaneHeader({
    super.key,
    this.zoomPanEnabled = true,
    this.isOverviewZoom = false,
    this.dragLockThresholdPercent = 40,
  });

  final bool zoomPanEnabled;
  final bool isOverviewZoom;
  final int dragLockThresholdPercent;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String hint = isOverviewZoom
        ? '全览缩放 · 放大至 ≥$dragLockThresholdPercent% 可拖动改期'
        : (zoomPanEnabled
            ? '滚轮缩放 · 右键拖拽 · Esc 取消拖移'
            : '拖入排期(30m) · 单击/框选新建');

    return Container(
      height: 36,
      padding: EdgeInsets.symmetric(horizontal: tokens.space3),
      decoration: BoxDecoration(
        color: tokens.bgCanvas,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Text(
            '日时间轴 · 00:00–24:00',
            style: AppTheme.tabular(textTheme.titleSmall!),
          ),
          SizedBox(width: tokens.space2),
          Expanded(
            child: Text(
              hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: textTheme.labelSmall?.copyWith(
                color: isOverviewZoom ? tokens.accentPrimary : tokens.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Translucent snapped preview rectangle shown during drag-drop or vertical
/// blank-slot creation.
class TimelineRangePreviewOverlay extends StatelessWidget {
  const TimelineRangePreviewOverlay({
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
    final TextTheme textTheme = Theme.of(context).textTheme;
    final double top = verticalPadding +
        layoutService.offsetYFromMinute(
          range.startMinute,
          pixelsPerMinute: pixelsPerMinute,
        );
    final double height =
        (range.durationMinutes * pixelsPerMinute).clamp(15.0, 1440.0);

    return Positioned(
      left: labelWidth,
      top: top,
      width: trackWidth,
      height: height,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: tokens.bgSelected.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: tokens.accentPrimary,
              width: tokens.borderWidth,
            ),
          ),
          child: Text(
            PeriodFormatters.formatScheduleRange(
              range.startMinute,
              range.endMinute,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.tabular(
              textTheme.labelSmall!.copyWith(
                fontSize: 10.5,
                color: tokens.accentPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indigo (`#4F46E5`) horizontal current-time line rendered when viewing today.
class TimelineCurrentTimeLine extends StatelessWidget {
  const TimelineCurrentTimeLine({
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
    final int nowMinute = (localNow.hour * 60) + localNow.minute;
    final double y = verticalPadding +
        layoutService.offsetYFromMinute(
          nowMinute,
          pixelsPerMinute: pixelsPerMinute,
        );

    return Positioned(
      left: labelWidth - 3,
      right: rightPadding,
      top: y - 3,
      height: 6,
      child: IgnorePointer(
        child: Row(
          children: <Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: tokens.accentPrimary,
                shape: BoxShape.circle,
              ),
            ),
            Expanded(
              child: Container(height: 1.5, color: tokens.accentPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
