import '../../core/utils/minute_utils.dart';
import '../models/desktop_note_snapshot.dart';
import '../models/task_item.dart';

/// Validated minute interval on the `00:00–24:00` day timeline.
class TimelineSlotRange {
  const TimelineSlotRange({
    required this.startMinute,
    required this.endMinute,
  });

  final int startMinute;
  final int endMinute;

  int get durationMinutes => endMinute - startMinute;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TimelineSlotRange &&
            startMinute == other.startMinute &&
            endMinute == other.endMinute);
  }

  @override
  int get hashCode => Object.hash(startMinute, endMinute);

  @override
  String toString() =>
      'TimelineSlotRange($startMinute..$endMinute)';
}

/// Result of a cursor-anchored vertical density zoom on the `00:00–24:00` grid.
class TimelineZoomResult {
  const TimelineZoomResult({
    required this.pixelsPerMinute,
    required this.scrollOffset,
  });

  final double pixelsPerMinute;
  final double scrollOffset;
}

/// Generic side-by-side column geometry for any scheduled timeline entry.
class TimelinePositionedItem<T> {
  const TimelinePositionedItem({
    required this.item,
    required this.startMinute,
    required this.endMinute,
    required this.columnIndex,
    required this.columnCount,
  });

  final T item;
  final int startMinute;
  final int endMinute;
  final int columnIndex;
  final int columnCount;
}

/// Positioned side-by-side column geometry for a scheduled task block.
class TimelineBlockLayout {
  const TimelineBlockLayout({
    required this.task,
    required this.columnIndex,
    required this.columnCount,
  });

  final TaskItem task;
  final int columnIndex;
  final int columnCount;

  int get startMinute => task.startMinute!;
  int get endMinute => task.endMinute!;
}

/// Pure-Dart timeline snapping, resizing, drag-creation, and overlap column
/// collision algorithm.
///
/// Strictly free of Flutter / UI dependencies so every coordinate rule is
/// unit-tested directly and reusable in V2.0 Android.
class TimelineLayoutService {
  const TimelineLayoutService();

  static const int snapStepMinutes = MinuteUtils.minTimelineSlotMinutes;
  static const int minDurationMinutes = MinuteUtils.minTimelineSlotMinutes;
  static const int defaultDropDurationMinutes =
      MinuteUtils.defaultTimelineDurationMinutes;
  static const int defaultScrollMinute = 8 * 60;
  static const double overviewZoomRatioThreshold = 0.40;
  static const int defaultDragLockThresholdPercent = 40;

  /// Returns how many hours to step between rendered hour labels so labels
  /// never collide at dense overview zoom levels (down to 20%).
  int hourLabelStep(double pixelsPerMinute) {
    final double hourHeight = 60.0 * pixelsPerMinute;
    if (hourHeight >= 22.0) {
      return 1;
    }
    if (hourHeight >= 11.0) {
      return 2;
    }
    return 3;
  }

  /// Returns whether half-hour hairline grid lines have enough vertical room.
  bool shouldShowHalfHourLines(double pixelsPerMinute) {
    return (60.0 * pixelsPerMinute) >= 34.0;
  }

  /// Returns true when zoomed out strictly below [lockThresholdPercent]% of
  /// [defaultPpm], where direct block drag-move and edge resizing are locked
  /// against misclicks. A threshold of `0` disables the lock completely.
  bool isOverviewZoom(
    double pixelsPerMinute, {
    required double defaultPpm,
    int lockThresholdPercent = defaultDragLockThresholdPercent,
  }) {
    if (defaultPpm <= 0 || lockThresholdPercent <= 0) {
      return false;
    }
    final double thresholdRatio = lockThresholdPercent.clamp(0, 100) / 100.0;
    return (pixelsPerMinute / defaultPpm) < (thresholdRatio - 1e-9);
  }

  /// Rounds [rawMinute] to the nearest [step] (default 15 min) within `[min, max]`.
  int snapMinute(
    double rawMinute, {
    int step = snapStepMinutes,
    int min = MinuteUtils.minStartMinute,
    int max = MinuteUtils.maxEndMinute,
  }) {
    final int snapped = (rawMinute / step).round() * step;
    return snapped.clamp(min, max);
  }

  /// Floors [rawMinute] to the containing [step] slot (ideal for blank-slot tap).
  int snapFloorMinute(
    double rawMinute, {
    int step = snapStepMinutes,
    int min = MinuteUtils.minStartMinute,
    int max = MinuteUtils.maxEndMinute - minDurationMinutes,
  }) {
    final int floored = (rawMinute / step).floor() * step;
    return floored.clamp(min, max);
  }

  double minuteFromOffsetY(
    double dy, {
    required double pixelsPerMinute,
  }) {
    if (pixelsPerMinute <= 0) {
      return 0;
    }
    return (dy / pixelsPerMinute).clamp(
      MinuteUtils.minStartMinute.toDouble(),
      MinuteUtils.maxEndMinute.toDouble(),
    );
  }

  double offsetYFromMinute(
    int minute, {
    required double pixelsPerMinute,
  }) {
    return minute * pixelsPerMinute;
  }

  /// Computes a clamped vertical scale (`pixelsPerMinute`) and scroll offset
  /// that keeps the timestamp currently under [cursorViewportY] stationary.
  TimelineZoomResult computeCursorAnchoredZoom({
    required double currentPpm,
    required double zoomFactor,
    required double minPpm,
    required double maxPpm,
    required double currentScrollOffset,
    required double cursorViewportY,
    required double verticalPadding,
    required double viewportHeight,
  }) {
    final double safeCurrent = currentPpm <= 0 ? minPpm : currentPpm;
    final double nextPpm = (safeCurrent * zoomFactor).clamp(minPpm, maxPpm);
    final double minuteUnderCursor =
        ((currentScrollOffset + cursorViewportY - verticalPadding) /
                safeCurrent)
            .clamp(
      MinuteUtils.minStartMinute.toDouble(),
      MinuteUtils.maxEndMinute.toDouble(),
    );
    final double nextContentHeight =
        (MinuteUtils.maxEndMinute * nextPpm) + (verticalPadding * 2);
    final double maxScroll = nextContentHeight > viewportHeight
        ? nextContentHeight - viewportHeight
        : 0.0;
    final double nextScroll =
        ((minuteUnderCursor * nextPpm) + verticalPadding - cursorViewportY)
            .clamp(0.0, maxScroll);
    return TimelineZoomResult(
      pixelsPerMinute: nextPpm,
      scrollOffset: nextScroll,
    );
  }

  /// Computes a scheduled slot when dropping an unscheduled task or tapping a
  /// blank slot. Defaults to 30 minutes and clamps cleanly near `24:00`.
  TimelineSlotRange computeDropSchedule({
    required int snappedStartMinute,
    int defaultDurationMinutes = defaultDropDurationMinutes,
  }) {
    final int duration = defaultDurationMinutes < minDurationMinutes
        ? minDurationMinutes
        : defaultDurationMinutes;
    final int clampedStart = snappedStartMinute.clamp(
      MinuteUtils.minStartMinute,
      MinuteUtils.maxEndMinute - minDurationMinutes,
    );
    final int end = (clampedStart + duration).clamp(
      clampedStart + minDurationMinutes,
      MinuteUtils.maxEndMinute,
    );
    return TimelineSlotRange(startMinute: clampedStart, endMinute: end);
  }

  /// Moves an existing scheduled block to [targetStartMinute] while preserving
  /// its exact duration and clamping inside `0..1440`.
  TimelineSlotRange computeMoveSchedule({
    required int targetStartMinute,
    required int originalDurationMinutes,
  }) {
    final int duration = originalDurationMinutes.clamp(
      1,
      MinuteUtils.maxEndMinute,
    );
    final int clampedStart = targetStartMinute.clamp(
      MinuteUtils.minStartMinute,
      MinuteUtils.maxEndMinute - duration,
    );
    return TimelineSlotRange(
      startMinute: clampedStart,
      endMinute: clampedStart + duration,
    );
  }

  /// Resizes the top edge while preserving minimum 15-minute duration.
  TimelineSlotRange computeResizeTop({
    required int originalStartMinute,
    required int originalEndMinute,
    required int snappedNewStartMinute,
  }) {
    final int maxStart = originalEndMinute - minDurationMinutes;
    if (maxStart < MinuteUtils.minStartMinute) {
      return TimelineSlotRange(
        startMinute: originalStartMinute,
        endMinute: originalEndMinute,
      );
    }
    final int clampedStart = snappedNewStartMinute.clamp(
      MinuteUtils.minStartMinute,
      maxStart,
    );
    return TimelineSlotRange(
      startMinute: clampedStart,
      endMinute: originalEndMinute,
    );
  }

  /// Resizes the bottom edge while preserving minimum 15-minute duration.
  TimelineSlotRange computeResizeBottom({
    required int originalStartMinute,
    required int originalEndMinute,
    required int snappedNewEndMinute,
  }) {
    final int minEnd = originalStartMinute + minDurationMinutes;
    if (minEnd > MinuteUtils.maxEndMinute) {
      return TimelineSlotRange(
        startMinute: originalStartMinute,
        endMinute: originalEndMinute,
      );
    }
    final int clampedEnd = snappedNewEndMinute.clamp(
      minEnd,
      MinuteUtils.maxEndMinute,
    );
    return TimelineSlotRange(
      startMinute: originalStartMinute,
      endMinute: clampedEnd,
    );
  }

  /// Computes a valid drag-selected creation range from [anchorMinute] to
  /// [currentMinute] (supporting both downward and upward drags).
  TimelineSlotRange computeDragCreateRange({
    required int anchorMinute,
    required int currentMinute,
  }) {
    final int clampedAnchor = anchorMinute.clamp(
      MinuteUtils.minStartMinute,
      MinuteUtils.maxEndMinute,
    );
    final int clampedCurrent = currentMinute.clamp(
      MinuteUtils.minStartMinute,
      MinuteUtils.maxEndMinute,
    );

    final int low =
        clampedAnchor <= clampedCurrent ? clampedAnchor : clampedCurrent;
    final int high =
        clampedAnchor <= clampedCurrent ? clampedCurrent : clampedAnchor;

    if (high - low < minDurationMinutes) {
      final int start = low.clamp(
        MinuteUtils.minStartMinute,
        MinuteUtils.maxEndMinute - minDurationMinutes,
      );
      return TimelineSlotRange(
        startMinute: start,
        endMinute: start + minDurationMinutes,
      );
    }
    return TimelineSlotRange(startMinute: low, endMinute: high);
  }

  /// Assigns side-by-side columns to overlapping scheduled tasks.
  ///
  /// Uses half-open overlap `[start, end)`: touching intervals (`09:00–09:30`
  /// and `09:30–10:00`) do NOT collide and each spans full width (`1/1`).
  List<TimelineBlockLayout> layoutBlocks(List<TaskItem> tasks) {
    final List<TaskItem> scheduled = tasks
        .where((TaskItem t) => !t.isDeleted && t.isScheduled)
        .toList()
      ..sort(_compareForLayout);

    final List<TimelinePositionedItem<TaskItem>> positioned = _layoutIntervals(
      scheduled,
      startOf: (TaskItem t) => t.startMinute!,
      endOf: (TaskItem t) => t.endMinute!,
    );
    return List<TimelineBlockLayout>.unmodifiable(<TimelineBlockLayout>[
      for (final TimelinePositionedItem<TaskItem> p in positioned)
        TimelineBlockLayout(
          task: p.item,
          columnIndex: p.columnIndex,
          columnCount: p.columnCount,
        ),
    ]);
  }

  /// Pads minute-precise tasks to readable touch cards. Columns use the padded
  /// extents, while editing, labels, reminders and conflict checks use the item.
  List<TimelinePositionedItem<TaskItem>> layoutTouchBlocks(
    List<TaskItem> tasks, {
    required double pixelsPerMinute,
  }) {
    if (!pixelsPerMinute.isFinite || pixelsPerMinute <= 0) {
      throw ArgumentError.value(pixelsPerMinute, 'pixelsPerMinute');
    }
    final int minimum = (20 / pixelsPerMinute).clamp(1.0, 1440.0).ceil();
    int top(TaskItem task) {
      final int extra = minimum - (task.endMinute! - task.startMinute!);
      if (extra <= 0) return task.startMinute!;
      return (task.startMinute! - extra ~/ 2).clamp(0, 1440 - minimum);
    }

    int bottom(TaskItem task) =>
        task.endMinute!.clamp(top(task) + minimum, 1440);
    final List<TaskItem> scheduled =
        tasks.where((t) => !t.isDeleted && t.isScheduled).toList()
          ..sort((a, b) {
            final int order = top(a).compareTo(top(b));
            return order != 0 ? order : _compareForLayout(a, b);
          });
    return _layoutIntervals(scheduled, startOf: top, endOf: bottom);
  }

  /// Assigns side-by-side columns to overlapping Desktop Note scheduled entries.
  List<TimelinePositionedItem<DesktopNoteTaskEntry>> layoutNoteBlocks(
    List<DesktopNoteTaskEntry> entries,
  ) {
    final List<DesktopNoteTaskEntry> scheduled = entries
        .where((DesktopNoteTaskEntry e) => !e.isCancelled && e.isScheduled)
        .toList()
      ..sort(_compareNoteEntryForLayout);

    return _layoutIntervals(
      scheduled,
      startOf: (DesktopNoteTaskEntry e) => e.startMinute!,
      endOf: (DesktopNoteTaskEntry e) => e.endMinute!,
    );
  }

  List<TimelinePositionedItem<T>> _layoutIntervals<T>(
    List<T> sortedItems, {
    required int Function(T item) startOf,
    required int Function(T item) endOf,
  }) {
    if (sortedItems.isEmpty) {
      return const <Never>[];
    }

    final List<TimelinePositionedItem<T>> result = <TimelinePositionedItem<T>>[];
    final List<T> cluster = <T>[];
    int clusterMaxEnd = -1;

    for (final T item in sortedItems) {
      final int start = startOf(item);
      final int end = endOf(item);
      if (cluster.isEmpty || start < clusterMaxEnd) {
        cluster.add(item);
        if (end > clusterMaxEnd) {
          clusterMaxEnd = end;
        }
      } else {
        _assignClusterColumnsGeneric(
          cluster,
          result,
          startOf: startOf,
          endOf: endOf,
        );
        cluster
          ..clear()
          ..add(item);
        clusterMaxEnd = end;
      }
    }
    if (cluster.isNotEmpty) {
      _assignClusterColumnsGeneric(
        cluster,
        result,
        startOf: startOf,
        endOf: endOf,
      );
    }

    return List<TimelinePositionedItem<T>>.unmodifiable(result);
  }

  void _assignClusterColumnsGeneric<T>(
    List<T> cluster,
    List<TimelinePositionedItem<T>> out, {
    required int Function(T item) startOf,
    required int Function(T item) endOf,
  }) {
    final List<int> columnEndMinutes = <int>[];
    final List<({T item, int start, int end, int col})> assigned =
        <({T item, int start, int end, int col})>[];

    for (final T item in cluster) {
      final int start = startOf(item);
      final int end = endOf(item);
      int targetCol = -1;
      for (int c = 0; c < columnEndMinutes.length; c++) {
        if (columnEndMinutes[c] <= start) {
          targetCol = c;
          break;
        }
      }
      if (targetCol == -1) {
        targetCol = columnEndMinutes.length;
        columnEndMinutes.add(end);
      } else {
        columnEndMinutes[targetCol] = end;
      }
      assigned.add((item: item, start: start, end: end, col: targetCol));
    }

    final int columnCount = columnEndMinutes.length;
    for (final ({T item, int start, int end, int col}) entry in assigned) {
      out.add(
        TimelinePositionedItem<T>(
          item: entry.item,
          startMinute: entry.start,
          endMinute: entry.end,
          columnIndex: entry.col,
          columnCount: columnCount,
        ),
      );
    }
  }

  static int _compareNoteEntryForLayout(
    DesktopNoteTaskEntry a,
    DesktopNoteTaskEntry b,
  ) {
    final int startCmp = a.startMinute!.compareTo(b.startMinute!);
    if (startCmp != 0) {
      return startCmp;
    }
    final int endCmp = b.endMinute!.compareTo(a.endMinute!);
    if (endCmp != 0) {
      return endCmp;
    }
    return a.id.compareTo(b.id);
  }

  static int _compareForLayout(TaskItem a, TaskItem b) {
    final int startCmp = a.startMinute!.compareTo(b.startMinute!);
    if (startCmp != 0) {
      return startCmp;
    }
    // Longer blocks placed first for cleaner visual packing
    final int endCmp = b.endMinute!.compareTo(a.endMinute!);
    if (endCmp != 0) {
      return endCmp;
    }
    final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
    if (sortCmp != 0) {
      return sortCmp;
    }
    final int createdCmp = a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
    if (createdCmp != 0) {
      return createdCmp;
    }
    return a.id.compareTo(b.id);
  }
}
