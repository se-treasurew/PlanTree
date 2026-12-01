import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/services/day_pane_layout_service.dart';
import 'package:plantree/presentation/widgets/period_formatters.dart';

void main() {
  const DayPaneLayoutService service = DayPaneLayoutService();

  group('DayPaneLayoutService', () {
    test('computes default balanced widths and exact sum conservation at 1200px', () {
      final DayPaneComputedWidths widths = service.computeWidths(
        totalWidth: 1200.0,
        showSidebar: true,
        showTimeline: true,
        prefs: const DayPaneLayoutPrefs(),
        dividerWidth: 6.0,
      );

      expect(widths.sidebarWidth, 240.0);
      expect(widths.centerWidth, closeTo(474.0, 0.01));
      expect(widths.timelineWidth, closeTo(474.0, 0.01));
      expect(
        widths.sidebarWidth + widths.centerWidth + widths.timelineWidth + 12.0,
        closeTo(1200.0, 0.01),
      );
    });

    test('clamps sidebar resize between 180px and 380px without crushing panes', () {
      const DayPaneLayoutPrefs initial = DayPaneLayoutPrefs();
      final DayPaneLayoutPrefs widened = service.resizeSidebarByDelta(
        totalWidth: 1200.0,
        showTimeline: true,
        current: initial,
        deltaX: 90.0,
        dividerWidth: 6.0,
      );
      expect(widened.sidebarWidth, 330.0);

      final DayPaneLayoutPrefs maxed = service.resizeSidebarByDelta(
        totalWidth: 1200.0,
        showTimeline: true,
        current: widened,
        deltaX: 300.0,
        dividerWidth: 6.0,
      );
      expect(maxed.sidebarWidth, 380.0);

      final DayPaneLayoutPrefs minned = service.resizeSidebarByDelta(
        totalWidth: 1200.0,
        showTimeline: true,
        current: maxed,
        deltaX: -500.0,
        dividerWidth: 6.0,
      );
      expect(minned.sidebarWidth, 180.0);
    });

    test('clamps center/timeline resize respecting both minimum pane widths', () {
      const DayPaneLayoutPrefs initial = DayPaneLayoutPrefs();
      final DayPaneLayoutPrefs widerCenter = service.resizeTimelineSplitByDelta(
        totalWidth: 1200.0,
        showSidebar: true,
        current: initial,
        deltaX: 100.0,
        dividerWidth: 6.0,
      );
      final DayPaneComputedWidths computed = service.computeWidths(
        totalWidth: 1200.0,
        showSidebar: true,
        showTimeline: true,
        prefs: widerCenter,
        dividerWidth: 6.0,
      );
      expect(computed.centerWidth, closeTo(574.0, 0.5));
      expect(computed.timelineWidth, closeTo(374.0, 0.5));

      // Extreme right drag still preserves minTimelineWidth (260px)
      final DayPaneLayoutPrefs extremeRight = service.resizeTimelineSplitByDelta(
        totalWidth: 1200.0,
        showSidebar: true,
        current: widerCenter,
        deltaX: 600.0,
        dividerWidth: 6.0,
      );
      final DayPaneComputedWidths rightClamped = service.computeWidths(
        totalWidth: 1200.0,
        showSidebar: true,
        showTimeline: true,
        prefs: extremeRight,
        dividerWidth: 6.0,
      );
      expect(rightClamped.timelineWidth, closeTo(260.0, 0.5));

      // Extreme left drag still preserves minCenterWidth (280px)
      final DayPaneLayoutPrefs extremeLeft = service.resizeTimelineSplitByDelta(
        totalWidth: 1200.0,
        showSidebar: true,
        current: widerCenter,
        deltaX: -600.0,
        dividerWidth: 6.0,
      );
      final DayPaneComputedWidths leftClamped = service.computeWidths(
        totalWidth: 1200.0,
        showSidebar: true,
        showTimeline: true,
        prefs: extremeLeft,
        dividerWidth: 6.0,
      );
      expect(leftClamped.centerWidth, closeTo(280.0, 0.5));
    });

    test('handles hidden sidebar, hidden timeline, and ultra-narrow viewports without overflow', () {
      final DayPaneComputedWidths noTimeline = service.computeWidths(
        totalWidth: 900.0,
        showSidebar: true,
        showTimeline: false,
        prefs: const DayPaneLayoutPrefs(sidebarWidth: 300.0),
        dividerWidth: 6.0,
      );
      expect(noTimeline.sidebarWidth, 300.0);
      expect(noTimeline.centerWidth, 594.0);
      expect(noTimeline.timelineWidth, 0.0);

      final DayPaneComputedWidths narrow = service.computeWidths(
        totalWidth: 500.0,
        showSidebar: true,
        showTimeline: true,
        prefs: const DayPaneLayoutPrefs(),
        dividerWidth: 6.0,
      );
      expect(narrow.sidebarWidth, greaterThan(0));
      expect(narrow.centerWidth, greaterThan(0));
      expect(narrow.timelineWidth, greaterThan(0));
      expect(
        narrow.sidebarWidth + narrow.centerWidth + narrow.timelineWidth + 12.0,
        closeTo(500.0, 0.01),
      );
    });
  });

  group('PeriodFormatters week & cross-month helpers', () {
    test('formats same-year and cross-year ISO week tooltips and month boundaries', () {
      expect(
        PeriodFormatters.formatWeekRangeTooltip(Granularity.week, '2026-W49'),
        '2026-W49 · 11/30–12/06',
      );
      expect(
        PeriodFormatters.formatWeekRangeTooltip(Granularity.week, '2026-W01'),
        '2026-W01 · 2025/12/29–2026/01/04',
      );
      expect(
        PeriodFormatters.formatWeekRangeTooltip(Granularity.month, '2026-12'),
        isNull,
      );
      expect(
        PeriodFormatters.formatMonthBoundaryLabel(DateTime(2026, 12, 1), crossYear: false),
        '12月',
      );
      expect(
        PeriodFormatters.formatMonthBoundaryLabel(DateTime(2027, 1, 1), crossYear: true),
        '2027年1月',
      );
      expect(
        PeriodFormatters.formatGranularitySectionTitle(
          Granularity.week,
          '2026-W50',
          isCurrentPeriod: false,
        ),
        '该周 · 2026-W50',
      );
    });
  });
}
