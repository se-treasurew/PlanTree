import 'package:flutter/gestures.dart' show kPrecisePointerPanSlop;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/task_item.dart';
import '../../widgets/threshold_draggable.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

const timeDropHint = '未改期。请拖到顶部改期栏或同粒度的任务上。';

/// A full card has a fixed task. A dense surface has one draggable for all
/// visible tasks. Freeze the hit task at the gesture origin in both cases.
final class WorkspaceDragData {
  TaskItem? _task;
  TaskItem? get task => _task;
  late Offset _origin;
  Offset get origin => _origin;
  late WorkspaceTreeController _owner;
  late bool _graph;
  late bool _time;
  String? _board;

  bool matches(WorkspaceTreeController c) =>
      task != null &&
      identical(_owner, c) &&
      c.graph == _graph &&
      c.byTime == _time &&
      c.layout.board?.key == _board &&
      !c.editor.dragCancelled;
}

class WorkspaceTaskDrag extends StatefulWidget {
  const WorkspaceTaskDrag({
    super.key,
    required this.controller,
    required this.sourceAt,
    required this.child,
  });

  final WorkspaceTreeController controller;
  final TaskItem? Function(Offset global) sourceAt;
  final Widget child;

  @override
  State<WorkspaceTaskDrag> createState() => _WorkspaceTaskDragState();
}

class _WorkspaceTaskDragState extends State<WorkspaceTaskDrag> {
  final _data = WorkspaceDragData();

  Offset _anchor(
    Draggable<Object> draggable,
    BuildContext context,
    Offset global,
  ) {
    final c = widget.controller;
    _data
      .._origin = global
      .._owner = c
      .._graph = c.graph
      .._time = c.byTime
      .._board = c.layout.board?.key
      .._task = widget.sourceAt(global);
    return Offset.zero;
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final time = controller.byTime;
    void start() {
      if (_data.matches(controller)) controller.draggingTask.value = _data.task;
    }

    void finish() {
      if (_data.task case final task?) controller.endTaskDrag(task);
    }

    void cancel(Velocity _, Offset _) {
      finish();
      if (time &&
          context.mounted &&
          controller.byTime &&
          !controller.editor.dragCancelled) {
        planningMessage(context, timeDropHint);
      }
    }

    final feedback = controller.graph
        ? const SizedBox.shrink()
        : Builder(
            builder: (ctx) {
              final task = _data.task;
              if (task == null) return const SizedBox.shrink();
              return FractionalTranslation(
                translation: const Offset(-.5, -1.15),
                child: WorkspaceDragLabel(time: time, task: task),
              );
            },
          );
    if (Theme.of(context).platform == TargetPlatform.android) {
      return LongPressDraggable<WorkspaceDragData>(
        data: _data,
        maxSimultaneousDrags: 1,
        rootOverlay: true,
        delay: const Duration(milliseconds: 300),
        onDragStarted: start,
        onDragCompleted: finish,
        onDraggableCanceled: cancel,
        dragAnchorStrategy: _anchor,
        feedback: feedback,
        child: widget.child,
      );
    }
    return ThresholdDraggable<WorkspaceDragData>(
      data: _data,
      maxSimultaneousDrags: 1,
      rootOverlay: true,
      // Match the enclosing viewer so slow mouse movement starts a drag.
      dragSlop: kPrecisePointerPanSlop,
      onDragStarted: start,
      onDragCompleted: finish,
      onDraggableCanceled: cancel,
      dragAnchorStrategy: _anchor,
      feedback: feedback,
      child: widget.child,
    );
  }
}

class WorkspaceDragLabel extends StatelessWidget {
  const WorkspaceDragLabel({
    super.key,
    required this.task,
    required this.time,
    this.destination,
  });

  final TaskItem task;
  final bool time;
  final String? destination;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('workspace-drag-label'),
      constraints: const BoxConstraints(maxWidth: 212),
      padding: EdgeInsets.symmetric(horizontal: t.space3, vertical: t.space2),
      decoration: BoxDecoration(
        color: t.bgSelected,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.accentPrimary, width: t.borderWidth),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${time ? '改期' : '改挂'} · ${task.title}',
            style: style.bodyMedium?.copyWith(color: t.accentPrimary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (destination case final target?)
            Text(
              '→ $target',
              style: style.bodySmall?.copyWith(
                color: t.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }
}
