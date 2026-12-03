part of 'mobile_goal_tree_graph_scene.dart';

typedef _Reparent = void Function(TaskItem source, TaskItem? target);

class _TreeDragController extends ChangeNotifier {
  _TreeDragController(TickerProvider tickerProvider) {
    _ticker = tickerProvider.createTicker(_panAtEdge);
  }

  static const TaskRelationService _relations = TaskRelationService();

  late final Ticker _ticker;
  _TreeDragSession? session;
  Duration? _lastFrame;

  TreeDetachState get detachState => switch (session) {
    _TreeDragSession(overDetach: true) => TreeDetachState.hovered,
    _TreeDragSession(canDetach: true) => TreeDetachState.available,
    _ => TreeDetachState.idle,
  };

  void begin({
    required TreeGraphNodeLayout source,
    required Offset pointer,
    required MobileGoalTreeViewport viewport,
    required TreeGraphLayoutResult layout,
    required AppTokens tokens,
  }) {
    if (session != null) return;
    viewport.endGesture();
    session = _TreeDragSession(
      source,
      pointer,
      viewport,
      layout,
      tokens.touchTargetMin,
    );
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onAdditionalPointer);
    notifyListeners();
  }

  void move(Offset pointer, {required bool overToolbar}) {
    final _TreeDragSession? drag = session;
    if (drag == null) return;
    drag.updatePointer(pointer, overToolbar: overToolbar);
    if (drag.panDelta == Offset.zero) {
      _stopTicker();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
    notifyListeners();
  }

  void finish(
    Offset pointer,
    _Reparent onReparent, {
    required bool overToolbar,
  }) {
    final _TreeDragSession? drag = session;
    if (drag == null) return;
    if (!drag._moved) {
      cancel();
      return;
    }
    drag.updatePointer(pointer, overToolbar: overToolbar);
    final TaskItem? target = drag.target?.node.task;
    cancel();
    if (target != null || drag.overDetach) onReparent(drag.sourceTask, target);
  }

  bool cancel({bool notify = true}) {
    if (session == null) return false;
    session = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _onAdditionalPointer,
    );
    _stopTicker();
    if (notify) notifyListeners();
    return true;
  }

  void _onAdditionalPointer(PointerEvent event) {
    if (event is PointerDownEvent) cancel();
  }

  void _panAtEdge(Duration elapsed) {
    final _TreeDragSession? drag = session;
    if (drag == null) return;
    final Duration? lastFrame = _lastFrame;
    _lastFrame = elapsed;
    final double frames = lastFrame == null
        ? 1
        : ((elapsed - lastFrame).inMicroseconds / 16667).clamp(0.0, 2.0);
    if (frames == 0) return;
    if (!drag.viewport.panBy(drag.panDelta * frames)) {
      _stopTicker();
      return;
    }
    drag.updatePointer(drag.pointer, overToolbar: false);
    notifyListeners();
  }

  void _stopTicker() {
    _ticker.stop();
    _lastFrame = null;
  }

  @override
  void dispose() {
    cancel(notify: false);
    _ticker.dispose();
    super.dispose();
  }
}

class _TreeDragSession {
  _TreeDragSession(
    this.source,
    this.origin,
    this.viewport,
    this.layout,
    this.touchTargetMin,
  ) : pointer = origin,
      scale = viewport.scale;

  final TreeGraphNodeLayout source;
  final Offset origin;
  final MobileGoalTreeViewport viewport;
  final TreeGraphLayoutResult layout;
  final double touchTargetMin;
  final double scale;

  Offset pointer;
  TreeGraphNodeLayout? target;
  bool overDetach = false;
  bool _moved = false;

  TaskItem get sourceTask => source.node.task;
  bool get canDetach => sourceTask.parentId != null;

  bool get _insideViewport =>
      (Offset.zero & viewport.viewportSize).contains(pointer);

  bool get crossesPeriod {
    final TaskItem? parent = target?.node.task;
    return parent != null &&
        !_TreeDragController._relations.isParentPeriodMatching(
          childGranularity: sourceTask.granularity,
          childPeriodKey: sourceTask.periodKey,
          parent: parent,
        );
  }

  Offset get panDelta {
    if (!_moved || !_insideViewport || overDetach) return Offset.zero;
    final Size size = viewport.viewportSize;
    return computeTreeEdgePanDelta(
      cursor: pointer,
      viewport: size,
      hasParent: false,
      edgeBand: math.min(56, size.shortestSide / 3),
      maxSpeed: 9,
    );
  }

  void updatePointer(Offset point, {required bool overToolbar}) {
    pointer = point;
    _moved = _moved || (origin - point).distanceSquared >= 64;
    target = null;
    overDetach = _moved && canDetach && overToolbar;
    if (!_moved || !_insideViewport || overDetach) return;

    final TreeGraphNodeLayout? candidate = _treeDragHit(
      layout: layout,
      viewport: viewport,
      pointer: point,
      touchTargetMin: touchTargetMin,
    );
    if (candidate != null &&
        _TreeDragController._relations.canReparentByDrag(
          draggedTask: sourceTask,
          targetParent: candidate.node.task,
        )) {
      target = candidate;
    }
  }

  TreeGraphEdgeLayout? get previewEdge {
    final TreeGraphNodeLayout? parent = target;
    if (parent == null) return null;
    final Rect parentRect = treeNodeBounds(parent);
    final Rect sourceRect = treeNodeBounds(source);
    final bool horizontal =
        layout.orientation == TreeGraphOrientation.horizontal;
    final Offset from = horizontal
        ? parentRect.centerRight
        : parentRect.bottomCenter;
    final Offset to = horizontal ? sourceRect.centerLeft : sourceRect.topCenter;
    return TreeGraphEdgeLayout(
      fromTaskId: parent.node.task.id,
      toTaskId: sourceTask.id,
      fromX: from.dx,
      fromY: from.dy,
      toX: to.dx,
      toY: to.dy,
    );
  }
}
