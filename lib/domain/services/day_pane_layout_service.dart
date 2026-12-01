import 'dart:math' as math;

/// Persisted user-preferred pane proportions for the 3-pane Day View.
class DayPaneLayoutPrefs {
  const DayPaneLayoutPrefs({
    this.sidebarWidth = defaultSidebarWidth,
    this.timelineFraction = defaultTimelineFraction,
  });

  static const double defaultSidebarWidth = 240.0;
  static const double defaultTimelineFraction = 0.50;

  /// Preferred pixel width of the left upper-reference sidebar.
  final double sidebarWidth;

  /// Preferred fraction (`0.0..1.0`) of the remaining center+right width
  /// allocated to the right-side timeline pane when visible.
  final double timelineFraction;

  DayPaneLayoutPrefs copyWith({
    double? sidebarWidth,
    double? timelineFraction,
  }) {
    return DayPaneLayoutPrefs(
      sidebarWidth: sidebarWidth ?? this.sidebarWidth,
      timelineFraction: timelineFraction ?? this.timelineFraction,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DayPaneLayoutPrefs &&
            (sidebarWidth - other.sidebarWidth).abs() < 1e-6 &&
            (timelineFraction - other.timelineFraction).abs() < 1e-6);
  }

  @override
  int get hashCode =>
      Object.hash(sidebarWidth.roundToDouble(), (timelineFraction * 1000).round());
}

/// Concrete clamped pixel widths resolved for the current Day View viewport.
class DayPaneComputedWidths {
  const DayPaneComputedWidths({
    required this.sidebarWidth,
    required this.centerWidth,
    required this.timelineWidth,
  });

  final double sidebarWidth;
  final double centerWidth;
  final double timelineWidth;
}

/// Pure-Dart responsive 3-pane width clamping and horizontal drag-resize engine
/// for Day View (`DayReferenceSidebar` | `DayTaskPane` | `DayTimelinePane`).
class DayPaneLayoutService {
  const DayPaneLayoutService({
    this.minSidebarWidth = 180.0,
    this.maxSidebarWidth = 380.0,
    this.minCenterWidth = 280.0,
    this.minTimelineWidth = 260.0,
  });

  final double minSidebarWidth;
  final double maxSidebarWidth;
  final double minCenterWidth;
  final double minTimelineWidth;

  DayPaneComputedWidths computeWidths({
    required double totalWidth,
    required bool showSidebar,
    required bool showTimeline,
    required DayPaneLayoutPrefs prefs,
    double dividerWidth = 1.0,
  }) {
    final int dividerCount = (showSidebar ? 1 : 0) + (showTimeline ? 1 : 0);
    final double available = math.max(0.0, totalWidth - (dividerCount * dividerWidth));
    if (available <= 0.0) {
      return const DayPaneComputedWidths(
        sidebarWidth: 0.0,
        centerWidth: 0.0,
        timelineWidth: 0.0,
      );
    }

    if (!showSidebar && !showTimeline) {
      return DayPaneComputedWidths(
        sidebarWidth: 0.0,
        centerWidth: available,
        timelineWidth: 0.0,
      );
    }

    if (showSidebar && !showTimeline) {
      if (available >= minSidebarWidth + minCenterWidth) {
        final double maxAllowed =
            math.min(maxSidebarWidth, available - minCenterWidth);
        final double side =
            prefs.sidebarWidth.clamp(minSidebarWidth, maxAllowed);
        return DayPaneComputedWidths(
          sidebarWidth: side,
          centerWidth: available - side,
          timelineWidth: 0.0,
        );
      }
      final double ratio =
          (prefs.sidebarWidth / (prefs.sidebarWidth + minCenterWidth))
              .clamp(0.25, 0.45);
      final double side = available * ratio;
      return DayPaneComputedWidths(
        sidebarWidth: side,
        centerWidth: available - side,
        timelineWidth: 0.0,
      );
    }

    if (!showSidebar && showTimeline) {
      if (available >= minCenterWidth + minTimelineWidth) {
        final double tl = (available * prefs.timelineFraction)
            .clamp(minTimelineWidth, available - minCenterWidth);
        return DayPaneComputedWidths(
          sidebarWidth: 0.0,
          centerWidth: available - tl,
          timelineWidth: tl,
        );
      }
      final double tl = available * prefs.timelineFraction.clamp(0.30, 0.70);
      return DayPaneComputedWidths(
        sidebarWidth: 0.0,
        centerWidth: available - tl,
        timelineWidth: tl,
      );
    }

    // All three panes visible.
    final double minAll = minSidebarWidth + minCenterWidth + minTimelineWidth;
    if (available >= minAll) {
      final double maxSide = math.min(
        maxSidebarWidth,
        available - minCenterWidth - minTimelineWidth,
      );
      final double side = prefs.sidebarWidth.clamp(minSidebarWidth, maxSide);
      final double rem = available - side;
      final double tl = (rem * prefs.timelineFraction)
          .clamp(minTimelineWidth, rem - minCenterWidth);
      return DayPaneComputedWidths(
        sidebarWidth: side,
        centerWidth: rem - tl,
        timelineWidth: tl,
      );
    }

    final double side =
        available * (prefs.sidebarWidth / minAll).clamp(0.20, 0.35);
    final double rem = available - side;
    final double tl = rem * prefs.timelineFraction.clamp(0.30, 0.70);
    return DayPaneComputedWidths(
      sidebarWidth: side,
      centerWidth: rem - tl,
      timelineWidth: tl,
    );
  }

  /// Updates [DayPaneLayoutPrefs.sidebarWidth] after dragging the left splitter
  /// horizontally by [deltaX] logical pixels.
  DayPaneLayoutPrefs resizeSidebarByDelta({
    required double totalWidth,
    required bool showTimeline,
    required DayPaneLayoutPrefs current,
    required double deltaX,
    double dividerWidth = 1.0,
  }) {
    final DayPaneComputedWidths computed = computeWidths(
      totalWidth: totalWidth,
      showSidebar: true,
      showTimeline: showTimeline,
      prefs: current,
      dividerWidth: dividerWidth,
    );
    final int dividerCount = 1 + (showTimeline ? 1 : 0);
    final double available = math.max(0.0, totalWidth - (dividerCount * dividerWidth));
    final double minRemainder =
        minCenterWidth + (showTimeline ? minTimelineWidth : 0.0);
    final double maxAllowed = available >= minSidebarWidth + minRemainder
        ? math.min(maxSidebarWidth, available - minRemainder)
        : maxSidebarWidth;
    final double nextWidth = (computed.sidebarWidth + deltaX)
        .clamp(minSidebarWidth, math.max(minSidebarWidth, maxAllowed));
    return current.copyWith(sidebarWidth: nextWidth);
  }

  /// Updates [DayPaneLayoutPrefs.timelineFraction] after dragging the
  /// center↔timeline splitter horizontally by [deltaX] logical pixels.
  DayPaneLayoutPrefs resizeTimelineSplitByDelta({
    required double totalWidth,
    required bool showSidebar,
    required DayPaneLayoutPrefs current,
    required double deltaX,
    double dividerWidth = 1.0,
  }) {
    final DayPaneComputedWidths computed = computeWidths(
      totalWidth: totalWidth,
      showSidebar: showSidebar,
      showTimeline: true,
      prefs: current,
      dividerWidth: dividerWidth,
    );
    final double pairWidth = computed.centerWidth + computed.timelineWidth;
    if (pairWidth <= 0.0) {
      return current;
    }
    final double rawNextTimeline = computed.timelineWidth - deltaX;
    final double clampedTimeline = pairWidth >= minCenterWidth + minTimelineWidth
        ? rawNextTimeline.clamp(minTimelineWidth, pairWidth - minCenterWidth)
        : rawNextTimeline.clamp(pairWidth * 0.30, pairWidth * 0.70);
    return current.copyWith(
      timelineFraction: (clampedTimeline / pairWidth).clamp(0.15, 0.85),
    );
  }
}
