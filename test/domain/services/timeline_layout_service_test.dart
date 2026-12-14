import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/models/desktop_note_snapshot.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/timeline_layout_service.dart';

TaskItem _scheduled({
  required String id,
  required int start,
  required int end,
  double sortOrder = 0.0,
}) {
  return TaskItem(
    id: id,
    title: 'Task $id',
    granularity: Granularity.day,
    periodKey: '2026-11-30',
    originalPeriodKey: '2026-11-30',
    startMinute: start,
    endMinute: end,
    sortOrder: sortOrder,
    createdAtUtcMs: 1000,
    updatedAtUtcMs: 1000,
  );
}

void main() {
  const TimelineLayoutService service = TimelineLayoutService();

  test(
    'touch padding avoids visual collisions without changing real minutes',
    () {
      final first = _scheduled(id: 'a', start: 0, end: 1);
      final next = _scheduled(id: 'b', start: 1, end: 2);
      final last = _scheduled(id: 'c', start: 1439, end: 1440);
      final tasks = [
        last,
        next,
        first,
        next.copyWith(id: 'deleted', deletedAtUtcMs: 100),
      ];
      for (final ppm in [1.5, 2.5, 4.0]) {
        final results = service.layoutTouchBlocks(tasks, pixelsPerMinute: ppm);
        expect(results, hasLength(3));
        expect(results.first.startMinute, 0);
        expect(results.first.item, same(first));
        expect(results.first.item.endMinute, 1);
        expect(results.first.columnCount, 2);
        expect(results.first.columnIndex, isNot(results[1].columnIndex));
        expect(results.last.endMinute, 1440);
        expect(results.last.item.startMinute, 1439);
        for (final block in results) {
          expect(
            (block.endMinute - block.startMinute) * ppm,
            greaterThanOrEqualTo(20),
          );
        }
      }
      expect(service.layoutBlocks(tasks).first.columnCount, 1);
      expect(
        () => service.layoutTouchBlocks(tasks, pixelsPerMinute: 0),
        throwsArgumentError,
      );
    },
  );

  group('TimelineLayoutService snapping, drop, move, resize & drag-create', () {
    test('moves minute-level tasks without rounding their duration', () {
      expect(
        service.computeMoveSchedule(
          targetStartMinute: 1440,
          originalDurationMinutes: 3,
        ),
        const TimelineSlotRange(startMinute: 1437, endMinute: 1440),
      );
      expect(
        service.computeResizeTop(
          originalStartMinute: 1,
          originalEndMinute: 4,
          snappedNewStartMinute: 0,
        ),
        const TimelineSlotRange(startMinute: 1, endMinute: 4),
      );
      expect(
        service.computeResizeBottom(
          originalStartMinute: 1437,
          originalEndMinute: 1438,
          snappedNewEndMinute: 1440,
        ),
        const TimelineSlotRange(startMinute: 1437, endMinute: 1438),
      );
    });

    test('snaps minutes to 15-minute grid and clamps within 0..1440', () {
      expect(service.snapMinute(7.0), 0);
      expect(service.snapMinute(8.0), 15);
      expect(service.snapMinute(533.0), 540);
      expect(service.snapMinute(-20.0), 0);
      expect(service.snapMinute(1500.0), 1440);

      expect(service.snapFloorMinute(554.0), 540);
      expect(service.snapFloorMinute(555.0), 555);
      expect(service.snapFloorMinute(1439.0), 1425);
    });

    test('computes 30-minute default drop schedule and clamps near 24:00', () {
      expect(
        service.computeDropSchedule(snappedStartMinute: 540),
        const TimelineSlotRange(startMinute: 540, endMinute: 570),
      );
      expect(
        service.computeDropSchedule(snappedStartMinute: 1410),
        const TimelineSlotRange(startMinute: 1410, endMinute: 1440),
      );
      expect(
        service.computeDropSchedule(snappedStartMinute: 1425),
        const TimelineSlotRange(startMinute: 1425, endMinute: 1440),
      );
      expect(
        service.computeDropSchedule(snappedStartMinute: 1440),
        const TimelineSlotRange(startMinute: 1425, endMinute: 1440),
      );
    });

    test('preserves exact duration when moving and enforces 15m min on edge resize', () {
      expect(
        service.computeMoveSchedule(
          targetStartMinute: 1400,
          originalDurationMinutes: 60,
        ),
        const TimelineSlotRange(startMinute: 1380, endMinute: 1440),
      );

      expect(
        service.computeResizeTop(
          originalStartMinute: 540,
          originalEndMinute: 600,
          snappedNewStartMinute: 595,
        ),
        const TimelineSlotRange(startMinute: 585, endMinute: 600),
      );

      expect(
        service.computeResizeBottom(
          originalStartMinute: 540,
          originalEndMinute: 600,
          snappedNewEndMinute: 545,
        ),
        const TimelineSlotRange(startMinute: 540, endMinute: 555),
      );

      expect(
        service.computeResizeBottom(
          originalStartMinute: 1380,
          originalEndMinute: 1410,
          snappedNewEndMinute: 1500,
        ),
        const TimelineSlotRange(startMinute: 1380, endMinute: 1440),
      );
    });

    test('supports downward and upward vertical drag-create with 15m minimum', () {
      expect(
        service.computeDragCreateRange(anchorMinute: 540, currentMinute: 615),
        const TimelineSlotRange(startMinute: 540, endMinute: 615),
      );
      expect(
        service.computeDragCreateRange(anchorMinute: 615, currentMinute: 540),
        const TimelineSlotRange(startMinute: 540, endMinute: 615),
      );
      expect(
        service.computeDragCreateRange(anchorMinute: 600, currentMinute: 600),
        const TimelineSlotRange(startMinute: 600, endMinute: 615),
      );
      expect(
        service.computeDragCreateRange(anchorMinute: 1440, currentMinute: 1440),
        const TimelineSlotRange(startMinute: 1425, endMinute: 1440),
      );
    });

    test('computeCursorAnchoredZoom preserves minute under cursor and clamps bounds', () {
      // At 1.0 px/min, scroll 480, verticalPadding 12, cursorY 132 => minute = (480 + 132 - 12) / 1.0 = 600 (10:00).
      final TimelineZoomResult zoomedIn = service.computeCursorAnchoredZoom(
        currentPpm: 1.0,
        zoomFactor: 1.5,
        minPpm: 0.5,
        maxPpm: 2.5,
        currentScrollOffset: 480.0,
        cursorViewportY: 132.0,
        verticalPadding: 12.0,
        viewportHeight: 600.0,
      );
      expect(zoomedIn.pixelsPerMinute, closeTo(1.5, 0.0001));
      // Minute under cursor at new offset: (scrollOffset + 132 - 12) / 1.5 == 600.0
      final double preservedMinute =
          (zoomedIn.scrollOffset + 132.0 - 12.0) / zoomedIn.pixelsPerMinute;
      expect(preservedMinute, closeTo(600.0, 0.001));

      // Clamping to minPpm and maxPpm
      final TimelineZoomResult clampedMin = service.computeCursorAnchoredZoom(
        currentPpm: 0.6,
        zoomFactor: 0.5,
        minPpm: 0.5,
        maxPpm: 2.5,
        currentScrollOffset: 0.0,
        cursorViewportY: 100.0,
        verticalPadding: 12.0,
        viewportHeight: 600.0,
      );
      expect(clampedMin.pixelsPerMinute, 0.5);
      expect(clampedMin.scrollOffset, greaterThanOrEqualTo(0.0));

      final TimelineZoomResult clampedMax = service.computeCursorAnchoredZoom(
        currentPpm: 2.0,
        zoomFactor: 2.0,
        minPpm: 0.5,
        maxPpm: 2.5,
        currentScrollOffset: 2000.0,
        cursorViewportY: 200.0,
        verticalPadding: 12.0,
        viewportHeight: 600.0,
      );
      expect(clampedMax.pixelsPerMinute, 2.5);
    });
  });

  group('TimelineLayoutService overlap column layout', () {
    test('does not collide back-to-back touching tasks (09:00-09:30 & 09:30-10:00)', () {
      final List<TimelineBlockLayout> blocks = service.layoutBlocks(<TaskItem>[
        _scheduled(id: 'a', start: 540, end: 570),
        _scheduled(id: 'b', start: 570, end: 600),
      ]);

      expect(blocks, hasLength(2));
      expect(blocks[0].columnIndex, 0);
      expect(blocks[0].columnCount, 1);
      expect(blocks[1].columnIndex, 0);
      expect(blocks[1].columnCount, 1);
    });

    test('packs staggered chain into optimal 2 columns by reusing freed column', () {
      // A: 09:00-10:00, B: 09:30-11:00, C: 10:00-11:30
      // All 3 form one connected cluster; C reuses A's column 0.
      final List<TimelineBlockLayout> blocks = service.layoutBlocks(<TaskItem>[
        _scheduled(id: 'c', start: 600, end: 690),
        _scheduled(id: 'b', start: 570, end: 660),
        _scheduled(id: 'a', start: 540, end: 600),
      ]);

      final Map<String, TimelineBlockLayout> byId =
          <String, TimelineBlockLayout>{
        for (final TimelineBlockLayout b in blocks) b.task.id: b,
      };
      expect(byId['a']!.columnIndex, 0);
      expect(byId['a']!.columnCount, 2);
      expect(byId['b']!.columnIndex, 1);
      expect(byId['b']!.columnCount, 2);
      expect(byId['c']!.columnIndex, 0);
      expect(byId['c']!.columnCount, 2);
    });

    test('places triple simultaneous overlap into 3 side-by-side columns', () {
      final List<TimelineBlockLayout> blocks = service.layoutBlocks(<TaskItem>[
        _scheduled(id: 'a', start: 540, end: 600),
        _scheduled(id: 'b', start: 555, end: 615),
        _scheduled(id: 'c', start: 570, end: 630),
      ]);

      expect(blocks.map((TimelineBlockLayout b) => b.columnCount).toSet(), <int>{3});
      expect(blocks.map((TimelineBlockLayout b) => b.columnIndex).toSet(), <int>{0, 1, 2});
    });

    test('packs long spanning task beside sequential shorter tasks', () {
      final List<TimelineBlockLayout> blocks = service.layoutBlocks(<TaskItem>[
        _scheduled(id: 'long', start: 540, end: 720),
        _scheduled(id: 'short1', start: 540, end: 600),
        _scheduled(id: 'short2', start: 600, end: 660),
      ]);

      final Map<String, TimelineBlockLayout> byId =
          <String, TimelineBlockLayout>{
        for (final TimelineBlockLayout b in blocks) b.task.id: b,
      };
      expect(byId['long']!.columnIndex, 0);
      expect(byId['long']!.columnCount, 2);
      expect(byId['short1']!.columnIndex, 1);
      expect(byId['short2']!.columnIndex, 1);
    });

    test('layoutNoteBlocks packs overlapping note entries and ignores cancelled/unscheduled', () {
      final List<TimelinePositionedItem<DesktopNoteTaskEntry>> blocks =
          service.layoutNoteBlocks(const <DesktopNoteTaskEntry>[
        DesktopNoteTaskEntry(
          id: 'n1',
          title: '晨会',
          status: TaskStatus.todo,
          deferCount: 0,
          startMinute: 540,
          endMinute: 600,
        ),
        DesktopNoteTaskEntry(
          id: 'n2',
          title: '并行评审',
          status: TaskStatus.todo,
          deferCount: 0,
          startMinute: 570,
          endMinute: 630,
        ),
        DesktopNoteTaskEntry(
          id: 'n3',
          title: '午间复盘',
          status: TaskStatus.done,
          deferCount: 0,
          startMinute: 720,
          endMinute: 780,
        ),
        DesktopNoteTaskEntry(
          id: 'n_unsched',
          title: '无时间任务',
          status: TaskStatus.todo,
          deferCount: 0,
        ),
        DesktopNoteTaskEntry(
          id: 'n_cancel',
          title: '已取消',
          status: TaskStatus.cancelled,
          deferCount: 0,
          startMinute: 540,
          endMinute: 600,
        ),
      ]);

      expect(blocks, hasLength(3));
      final Map<String, TimelinePositionedItem<DesktopNoteTaskEntry>> byId =
          <String, TimelinePositionedItem<DesktopNoteTaskEntry>>{
        for (final TimelinePositionedItem<DesktopNoteTaskEntry> b in blocks)
          b.item.id: b,
      };
      expect(byId['n1']!.columnCount, 2);
      expect(byId['n2']!.columnCount, 2);
      expect(byId['n1']!.columnIndex, isNot(byId['n2']!.columnIndex));
      expect(byId['n3']!.columnCount, 1);
      expect(byId['n3']!.columnIndex, 0);
    });

    test('computes adaptive hour label step, half-hour visibility, and overview zoom guard down to 20%', () {
      expect(service.hourLabelStep(1.0), 1); // 60px/h
      expect(service.hourLabelStep(0.40), 1); // 24px/h
      expect(service.hourLabelStep(0.20), 2); // 12px/h (Main Panel 20%)
      expect(service.hourLabelStep(0.16), 3); // 9.6px/h (Desktop Note 20%)

      expect(service.shouldShowHalfHourLines(0.60), isTrue);
      expect(service.shouldShowHalfHourLines(0.50), isFalse);

      expect(service.isOverviewZoom(0.20, defaultPpm: 1.0), isTrue);
      expect(service.isOverviewZoom(0.39, defaultPpm: 1.0), isTrue);
      expect(service.isOverviewZoom(0.40, defaultPpm: 1.0), isFalse);
      expect(service.isOverviewZoom(0.16, defaultPpm: 0.8), isTrue);
      expect(service.isOverviewZoom(0.32, defaultPpm: 0.8), isFalse);

      // Configurable 0-100% threshold semantics
      expect(service.isOverviewZoom(0.20, defaultPpm: 1.0, lockThresholdPercent: 0), isFalse);
      expect(service.isOverviewZoom(0.16, defaultPpm: 0.8, lockThresholdPercent: 0), isFalse);
      expect(service.isOverviewZoom(0.70, defaultPpm: 1.0, lockThresholdPercent: 75), isTrue);
      expect(service.isOverviewZoom(0.75, defaultPpm: 1.0, lockThresholdPercent: 75), isFalse);
      expect(service.isOverviewZoom(0.87, defaultPpm: 1.0, lockThresholdPercent: 100), isTrue);
      expect(service.isOverviewZoom(1.00, defaultPpm: 1.0, lockThresholdPercent: 100), isFalse);
      expect(service.isOverviewZoom(0.79, defaultPpm: 0.8, lockThresholdPercent: 100), isTrue);
      expect(service.isOverviewZoom(0.80, defaultPpm: 0.8, lockThresholdPercent: 100), isFalse);
    });
  });
}
