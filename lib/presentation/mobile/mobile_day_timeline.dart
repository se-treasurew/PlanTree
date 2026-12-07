import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../core/utils/minute_utils.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/task_item.dart';
import '../../domain/services/timeline_layout_service.dart';
import '../providers/repository_providers.dart';
import '../views/day/timeline_grid_painter.dart';
import '../views/day/timeline_overlays.dart';
import '../widgets/period_formatters.dart';
import '../widgets/task_action_dialogs.dart';
import '../widgets/task_color_mark.dart';

part 'mobile_day_timeline_content.dart';
part 'mobile_day_timeline_controls.dart';
part 'mobile_day_timeline_drag.dart';
class MobileDayTimeline extends ConsumerStatefulWidget {
  const MobileDayTimeline({
    super.key,
    required this.date,
    required this.today,
    required this.scheduled,
    required this.onCreate,
    required this.onEdit,
    required this.onSchedule,
    required this.onUnschedule,
    this.allowBlankCreate = true,
  });

  final DateTime date;
  final DateTime today;
  final List<TaskItem> scheduled;
  final void Function(int startMinute, int endMinute) onCreate;
  final ValueChanged<TaskItem> onEdit;
  final void Function(TaskItem task, int startMinute, int endMinute) onSchedule;
  final ValueChanged<TaskItem> onUnschedule;
  final bool allowBlankCreate;

  @override
  ConsumerState<MobileDayTimeline> createState() => _MobileDayTimelineState();
}

class _MobileDayTimelineState extends ConsumerState<MobileDayTimeline> {
  static const double _initialOffset =
      TimelineLayoutService.defaultScrollMinute * _pixelsPerMinute;

  final ScrollController _scroll = ScrollController(
    initialScrollOffset: _initialOffset,
    keepScrollOffset: false,
  );
  late DateTime _now;
  Timer? _clock;
  String? _selectedId;
  _TimelineDrag? _drag;
  TimelineSlotRange? _preview;

  @override
  void initState() {
    super.initState();
    _now = widget.today;
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      final DateTime now = ref.read(localClockProvider)();
      if (_isToday || _isOnTimelineDate(now)) setState(() => _now = now);
    });
  }

  bool get _isToday => _isOnTimelineDate(_now);

  bool _isOnTimelineDate(DateTime time) =>
      PeriodKeyUtils.dateOnly(widget.date) == PeriodKeyUtils.dateOnly(time);

  @override
  void didUpdateWidget(covariant MobileDayTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.allowBlankCreate && _drag?.task == null) {
      _drag = null;
      _preview = null;
    }
    if (oldWidget.date != widget.date) {
      _selectedId = null;
      _drag = null;
      _preview = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scroll.jumpTo(_initialOffset);
      });
    }
    if (oldWidget.today != widget.today) _now = widget.today;
    if (_taskWithId(_selectedId) == null) _selectedId = null;

    final TaskItem? original = _drag?.task;
    if (original == null) return;
    final TaskItem? live = _taskWithId(original.id);
    if (live != null && original.hasSameSchedulingState(live)) return;
    _drag = null;
    _preview = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showTaskActionFeedback(
          context,
          '任务排期已变化，已取消本次调整',
          isError: true,
          touchTarget: true,
        );
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  TaskItem? _taskWithId(String? id) => widget.scheduled
      .where(
        (TaskItem task) => task.id == id && task.isScheduled && !task.isDeleted,
      )
      .firstOrNull;

  void _create(TimelineSlotRange range) =>
      widget.onCreate(range.startMinute, range.endMinute);

  void _createAt(double localY) {
    if (_drag != null) return;
    _create(
      _layout.computeDropSchedule(
        snappedStartMinute: _layout.snapFloorMinute(
          _layout.minuteFromOffsetY(localY, pixelsPerMinute: _pixelsPerMinute),
        ),
      ),
    );
  }

  void _select(TaskItem task) {
    if (_drag == null) setState(() => _selectedId = task.id);
  }

  void _beginResize(TaskItem task, bool start, double dy) => _begin(
    _TimelineDrag(
      start ? _DragMode.resizeStart : _DragMode.resizeEnd,
      dy,
      task: task,
    ),
  );

  Future<void> _pickTask() async {
    final String? id = await _showTimelineTasks(context, widget.scheduled);
    if (!mounted) return;
    final TaskItem? task = _taskWithId(id);
    if (task == null || !_scroll.hasClients) return;
    _select(task);
    _scroll.jumpTo(
      ((task.startMinute! * _pixelsPerMinute) - 32).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      ),
    );
  }

  void _begin(_TimelineDrag drag) {
    if (_drag != null) return;
    setState(() {
      _drag = drag;
      _selectedId = drag.task?.id;
    });
  }

  void _move(double globalY) {
    final _TimelineDrag? drag = _drag;
    if (drag == null) return;
    final TimelineSlotRange? next = drag.rangeAt(globalY);
    if (next != _preview) setState(() => _preview = next);
  }

  void _cancel() {
    if (_drag == null) return;
    setState(() {
      _drag = null;
      _preview = null;
    });
  }

  void _finish() {
    final _TimelineDrag? drag = _drag;
    final TimelineSlotRange? range = _preview;
    _cancel();
    if (drag == null || range == null) return;
    final TaskItem? task = drag.task;
    if (task == null) {
      _create(range);
    } else if (range.startMinute != task.startMinute ||
        range.endMinute != task.endMinute) {
      // Send the original task snapshot so the caller can reject stale edits.
      widget.onSchedule(task, range.startMinute, range.endMinute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final TaskItem? selected = _taskWithId(_selectedId);
    return Column(
      children: <Widget>[
        _TimelineToolbar(
          selected: selected,
          onCreate: () => _createAt(
            _scroll.offset.clamp(0.0, _scroll.position.maxScrollExtent),
          ),
          onPick: widget.scheduled.isEmpty
              ? null
              : () => unawaited(_pickTask()),
          onEdit: widget.onEdit,
          onUnschedule: widget.onUnschedule,
        ),
        Expanded(
          child: Listener(
            onPointerCancel: (_) => _cancel(),
            child: SingleChildScrollView(
              key: const ValueKey<String>('mobile_timeline_scroll'),
              controller: _scroll,
              child: _TimelineContent(
                tasks: widget.scheduled,
                currentTime: _isToday ? _now : null,
                selected: selected,
                preview: _preview,
                onBlankTap: widget.allowBlankCreate ? _createAt : null,
                onBlankHold: (LongPressStartDetails details) =>
                    _begin(_TimelineDrag.create(details)),
                onSelect: _select,
                onMoveStart: (TaskItem task, double dy) =>
                    _begin(_TimelineDrag(_DragMode.move, dy, task: task)),
                onResizeStart: _beginResize,
                onEdit: widget.onEdit,
                onMove: _move,
                onFinish: _finish,
                onCancel: _cancel,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
