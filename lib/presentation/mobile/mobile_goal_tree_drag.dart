part of 'mobile_goal_tree_graph_scene.dart';

typedef _Reparent = void Function(TaskItem source, TaskItem? target);

class _TreeDragController extends ChangeNotifier {
  _TreeDragController(
    TickerProvider tickerProvider, {
    required this.onHoverExpand,
  }) {
    _ticker = tickerProvider.createTicker(_panAtEdge);
  }

  static const TaskRelationService _relations = TaskRelationService();
  static const Duration _hoverExpandDelay = Duration(milliseconds: 600);

  final ValueChanged<String> onHoverExpand;
  late final Ticker _ticker;
  _TreeDragSession? session;
  Duration? _lastFrame;
  Timer? _hoverExpandTimer;
  String? _hoverExpandNodeId;

  TreeDetachState get detachState => switch (session) {
    _TreeDragSession(overDetach: true) => TreeDetachState.hovered,
    _TreeDragSession(canDetach: true) => TreeDetachState.available,
    _TreeDragSession() => TreeDetachState.draggingRoot,
    null => TreeDetachState.idle,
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
    session = _TreeDragSession(source, pointer, viewport, layout, tokens.touchTargetMin);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onAdditionalPointer);
    notifyListeners();
  }

  void updateLayout(TreeGraphLayoutResult nextLayout) {
    final _TreeDragSession? drag = session;
    if (drag == null) return;
    final TreeGraphNodeLayout nextSource = nextLayout.nodes.firstWhere(
      (TreeGraphNodeLayout node) => node.node.task.id == drag.sourceTask.id,
      orElse: () => drag.source,
    );
    drag.replaceLayout(nextLayout, nextSource);
    drag.updatePointer(drag.pointer, overToolbar: drag.overDetach);
    _syncHoverExpand(drag);
    notifyListeners();
  }

  void move(Offset pointer, {required bool overToolbar}) {
    final _TreeDragSession? drag = session;
    if (drag == null) return;
    drag.updatePointer(pointer, overToolbar: overToolbar);
    _syncHoverExpand(drag);
    if (drag.panDelta == Offset.zero) {
      _stopTicker();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
    notifyListeners();
  }

  void finish(Offset pointer, _Reparent onReparent, {required bool overToolbar}) {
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
    _cancelHoverExpand();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _onAdditionalPointer,
    );
    _stopTicker();
    if (notify) notifyListeners();
    return true;
  }

  void _syncHoverExpand(_TreeDragSession drag) {
    final TreeGraphNodeLayout? candidate = drag.hoverNode;
    final String? collapsedId = candidate != null &&
            candidate.isCollapsed &&
            drag.canExpandForDescendant(candidate)
        ? candidate.node.task.id
        : null;
    if (collapsedId == _hoverExpandNodeId) return;
    _cancelHoverExpand();
    if (collapsedId == null) return;
    _hoverExpandNodeId = collapsedId;
    _hoverExpandTimer = Timer(_hoverExpandDelay, () {
      if (session != null && _hoverExpandNodeId == collapsedId) {
        _hoverExpandNodeId = null;
        onHoverExpand(collapsedId);
      }
    });
  }

  void _cancelHoverExpand() {
    _hoverExpandTimer?.cancel();
    _hoverExpandTimer = null;
    _hoverExpandNodeId = null;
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
    _syncHoverExpand(drag);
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

  TreeGraphNodeLayout source;
  final Offset origin;
  final MobileGoalTreeViewport viewport;
  TreeGraphLayoutResult layout;
  final double touchTargetMin;
  final double scale;
  Offset pointer;
  TreeGraphNodeLayout? hoverNode;
  TreeGraphNodeLayout? target;
  bool overDetach = false;
  bool _moved = false;

  TaskItem get sourceTask => source.node.task;
  bool get canDetach => sourceTask.parentId != null;
  bool get _insideViewport =>
      (Offset.zero & viewport.viewportSize).contains(pointer);

  void replaceLayout(
    TreeGraphLayoutResult nextLayout,
    TreeGraphNodeLayout nextSource,
  ) {
    layout = nextLayout;
    source = nextSource;
  }

  bool isEligibleTarget(TreeGraphNodeLayout candidate) =>
      _TreeDragController._relations.canReparentByDrag(
        draggedTask: sourceTask,
        targetParent: candidate.node.task,
      );

  bool canExpandForDescendant(TreeGraphNodeLayout candidate) =>
      candidate.node.task.id != sourceTask.id &&
      candidate.node.task.granularity.dbValue > sourceTask.granularity.dbValue;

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
      hasParent: canDetach,
      edgeBand: math.min(52, size.shortestSide / 3),
      maxSpeed: 9,
    );
  }

  void updatePointer(Offset point, {required bool overToolbar}) {
    pointer = point;
    _moved = _moved || (origin - point).distanceSquared >= 64;
    hoverNode = null;
    target = null;
    overDetach = _moved && canDetach && overToolbar;
    if (!_moved || !_insideViewport || overDetach) return;
    hoverNode = _treeDragHit(
      layout: layout,
      viewport: viewport,
      pointer: point,
      touchTargetMin: touchTargetMin,
    );
    if (hoverNode case final TreeGraphNodeLayout hit
        when isEligibleTarget(hit)) {
      target = hit;
    }
  }

  TreeGraphEdgeLayout? get previewEdge =>
      _buildPreviewEdge(layout, viewport, sourceTask.id, target, pointer);
}
