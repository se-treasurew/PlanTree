import '../../domain/models/task_item.dart';
import 'threshold_draggable.dart';

/// Unified drag payload distinguishing Day View center task drags from right
/// timeline block drags so dragging a scheduled tile in the center list never
/// accidentally triggers unscheduling.
class TaskDragData {
  const TaskDragData({
    required this.task,
    required this.fromTimeline,
    this.grabOffset,
    this.cancelController,
  });

  final TaskItem task;
  final bool fromTimeline;
  final DragGrabOffset? grabOffset;
  final TimelineDragCancelController? cancelController;
}
