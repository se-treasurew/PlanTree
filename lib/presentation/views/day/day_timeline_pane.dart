import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/models/task_status.dart';
import '../../../domain/services/task_lifecycle_service.dart';
import '../../../domain/services/timeline_layout_service.dart';
import '../../widgets/task_context_menu.dart';
import '../../widgets/task_drag_data.dart';
import '../../widgets/threshold_draggable.dart';
import '../../widgets/timeline_slot_selection_surface.dart';
import '../../widgets/timeline_zoom_controls.dart';
import 'timeline_grid_painter.dart';
import 'timeline_overlays.dart';
import 'timeline_task_block.dart';

part 'day_timeline_input.dart';
part 'day_timeline_track.dart';

/// Optional right-side `00:00–24:00` day timeline pane scrolled to `08:00`.
///
/// Delegates all snapping, clamping, resize, overlap column, and cursor-anchored
/// zoom math to pure Dart [TimelineLayoutService].
class DayTimelinePane extends StatefulWidget {
  const DayTimelinePane({
    super.key,
    required this.scheduledTasks,
    required this.layoutService,
    required this.isToday,
    required this.localNow,
    required this.onScheduleTask,
    required this.onCreateScheduledSlot,
    required this.onEditTask,
    required this.onToggleDone,
    this.zoomPanEnabled = true,
    this.showLeftBorder = true,
    this.dragLockThresholdPercent =
        TimelineLayoutService.defaultDragLockThresholdPercent,
    this.onOpenTree,
    this.onUnscheduleTask,
    this.onDeferNext,
    this.onDeferPick,
    this.onCopyNext,
    this.onCopyPick,
    this.onChangeStatus,
    this.onDeleteTask,
  });

  static const double pixelsPerMinute = 1.0;
  static const double minPixelsPerMinute = 0.20;
  static const double maxPixelsPerMinute = 2.5;
  static const double labelWidth = 52.0;
  static const double verticalPadding = 12.0;
  static const double rightPadding = 12.0;

  final List<TaskItem> scheduledTasks;
  final TimelineLayoutService layoutService;
  final bool isToday;
  final DateTime localNow;
  final bool zoomPanEnabled;
  final bool showLeftBorder;
  final int dragLockThresholdPercent;
  final void Function(TaskItem task, int startMinute, int endMinute)
  onScheduleTask;
  final void Function(int startMinute, int endMinute) onCreateScheduledSlot;
  final ValueChanged<TaskItem> onEditTask;
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem>? onOpenTree;
  final ValueChanged<TaskItem>? onUnscheduleTask;
  final ValueChanged<TaskItem>? onDeferNext;
  final ValueChanged<TaskItem>? onDeferPick;
  final ValueChanged<TaskItem>? onCopyNext;
  final ValueChanged<TaskItem>? onCopyPick;
  final void Function(TaskItem task, TaskStatus status)? onChangeStatus;
  final ValueChanged<TaskItem>? onDeleteTask;

  @override
  State<DayTimelinePane> createState() => _DayTimelinePaneState();
}

class _DayTimelinePaneState extends State<DayTimelinePane>
    with _DayTimelineInput {
  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final List<TimelineBlockLayout> blocks = widget.layoutService.layoutBlocks(
      widget.scheduledTasks,
    );
    final double totalHeight =
        (1440 * _pixelsPerMinute) + (DayTimelinePane.verticalPadding * 2);
    final int scalePercent =
        (_pixelsPerMinute / DayTimelinePane.pixelsPerMinute * 100).round();
    final bool isDragLocked = widget.layoutService.isOverviewZoom(
      _pixelsPerMinute,
      defaultPpm: DayTimelinePane.pixelsPerMinute,
      lockThresholdPercent: widget.dragLockThresholdPercent,
    );
    final bool isDenseHeight =
        _pixelsPerMinute <
        (DayTimelinePane.pixelsPerMinute *
            TimelineLayoutService.overviewZoomRatioThreshold);

    return Container(
      key: const ValueKey<String>('day_timeline_pane'),
      decoration: BoxDecoration(
        color: tokens.bgSunken,
        border: widget.showLeftBorder
            ? Border(
                left: BorderSide(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TimelinePaneHeader(
            zoomPanEnabled: widget.zoomPanEnabled,
            isOverviewZoom: isDragLocked,
            dragLockThresholdPercent: widget.dragLockThresholdPercent,
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints viewport) {
                _lastViewportHeight = viewport.maxHeight;
                final double trackWidth =
                    (viewport.maxWidth -
                            DayTimelinePane.labelWidth -
                            DayTimelinePane.rightPadding)
                        .clamp(80.0, double.infinity);
                final TimelineSlotRange? activePreview =
                    _dragCreatePreview ?? _dropPreview;

                return Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: TimelineZoomPanSurface(
                        enabled: widget.zoomPanEnabled,
                        rightDragGuard: _rightDragGuard,
                        onWheelZoom: _applyZoom,
                        onPanDeltaY: _panByDeltaY,
                        child: SingleChildScrollView(
                          key: const ValueKey<String>('day_timeline_scroll'),
                          controller: _scrollController,
                          physics: widget.zoomPanEnabled
                              ? const NeverScrollableScrollPhysics()
                              : null,
                          child: DragTarget<TaskDragData>(
                            key: const ValueKey<String>('timeline_drop_target'),
                            onWillAcceptWithDetails:
                                (DragTargetDetails<TaskDragData> details) =>
                                    details.data.task.granularity ==
                                    Granularity.day,
                            onMove: _handleDropMove,
                            onLeave: (_) => setState(() => _dropPreview = null),
                            onAcceptWithDetails: _handleDropAccept,
                            builder: (BuildContext context, _, _) =>
                                _buildTrack(
                                  context,
                                  totalHeight: totalHeight,
                                  viewportWidth: viewport.maxWidth,
                                  trackWidth: trackWidth,
                                  activePreview: activePreview,
                                  blocks: blocks,
                                  isDragLocked: isDragLocked,
                                  isDenseHeight: isDenseHeight,
                                ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.zoomPanEnabled)
                      Positioned(
                        right: tokens.space3,
                        bottom: tokens.space3,
                        child: TimelineZoomControlsBar(
                          keyPrefix: 'day_timeline',
                          scalePercent: scalePercent,
                          onZoomOut: () => _applyZoom(
                            1.0 / TimelineZoomPanSurface.wheelZoomStep,
                            _lastViewportHeight / 2,
                          ),
                          onReset: _resetZoomAndPosition,
                          onZoomIn: () => _applyZoom(
                            TimelineZoomPanSurface.wheelZoomStep,
                            _lastViewportHeight / 2,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
