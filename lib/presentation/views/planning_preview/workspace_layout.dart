part of 'preview_controller.dart';

typedef _LayoutUndo = ({
  Map<String, CanvasPlacement> points,
  bool redo,
  String label,
});

/// One active board per live workspace. Switching views invalidates reads
/// in flight and never redirects an old gesture to the new board.
class WorkspaceLayout {
  WorkspaceLayout(this._c);
  static const _service = CanvasLayoutService();
  final WorkspaceTreeController _c;
  final motion = ValueNotifier<CanvasMove?>(null);
  final link = ValueNotifier<ForestNodeLayout<TreeDisplayNode>?>(null);
  bool get dragging => link.value != null || motion.value != null;
  final _monthCameras = <String, Matrix4>{};
  (double, double)? _timeViewport;
  CanvasBoard? _board;
  CanvasBoard? get board => _board;
  String? _key;
  int _request = 0;
  bool _saving = false;
  String? error;
  _LayoutUndo? _undo;
  Map<String, CanvasPlacement> _points = {};
  late CanvasPlacement _grabbed;
  bool snapToGrid = false;

  bool get active => _c.graph && _board?.free == true;
  bool get loading => !_c.tasksOnly && _board == null && error == null;
  bool get ready => _board != null && !_saving && !_c.saving && error == null;
  bool get canReverse => active && ready && _undo != null;
  bool get redo => _undo?.redo ?? false;
  String get label => _undo?.label ?? '';
  bool locked(String id) => active && _points[id]?.locked == true;

  // Monthly transforms are in screen pixels. Rotation can change both the
  // available width and card geometry, even while a different month is open.
  void updateTimeViewport(double width, double textScale) {
    final next = (width, textScale);
    if (_timeViewport == next) return;
    _timeViewport = next;
    _monthCameras.clear();
    _c.cameras.remove(TreePerspective.time);
  }

  void toggleGrid() {
    if (!active || !ready || dragging) return;
    snapToGrid = !snapToGrid;
    _c._updateEditor();
  }

  Future<String?> align(
    CanvasAlignment axis, {
    required Future<bool> Function() confirmOverlap,
  }) async {
    if (!active || !ready || dragging) return null;
    final ids = selection;
    if (ids.length < 2) return '请多选两张或更多卡片。';
    if (ids.every(locked)) return '所选卡片均已锁定，请先解锁。';
    final changes = _service.align({
      for (final id in ids) id: ?_points[id],
    }, axis);
    if (changes.isEmpty) return '可移动的卡片已对齐。';
    final tree = _c.projection;
    final before = _board;
    final stationary = tree
        .rows(_c.folded)
        .map((row) => row.node.nodeId)
        .where((id) => !changes.containsKey(id))
        .map((id) => _points[id])
        .nonNulls;
    if (_service.wouldOverlap(stationary, changes.values)) {
      if (!await confirmOverlap() || _c._disposed) return null;
      if (!active ||
          !ready ||
          before != _board ||
          tree != _c.projection ||
          dragging ||
          !setEquals(ids, selection)) {
        return '画布已变化，请重新选择。';
      }
    }
    await _save(free: true, changes: changes, label: '对齐卡片');
    return null;
  }

  void attach() {
    final key = _c.byTime ? CanvasBoard.timeKey(_c.month) : CanvasBoard.goalKey;
    if (key == _key) return;
    final old = _key;
    if (old != null && old != CanvasBoard.goalKey) {
      final camera = _c.cameras.remove(TreePerspective.time);
      if (camera != null) _monthCameras[old] = camera;
    }
    if (_monthCameras.remove(key) case final camera?) {
      _c.cameras[TreePerspective.time] = camera;
    }
    _key = key;
    if (!_c.tasksOnly) unawaited(_load(key));
  }

  Future<void> _load(String key) async {
    final request = ++_request;
    _board = null;
    _undo = null;
    _saving = false;
    error = null;
    _points = {};
    cancel();
    try {
      final saved = await _c.workspace.layouts.load(key);
      if (request != _request) return;
      _board = saved;
      _points = Map.of(saved.positions);
    } catch (_) {
      if (request != _request) return;
      error = '无法读取本机布局';
    }
    _c.editor.reconcile();
    _c._updateEditor();
  }

  void retry() {
    unawaited(_load(_key!));
    _c._updateEditor();
  }

  CanvasFrame frame(ForestLayout<TreeDisplayNode> base, double scale) {
    // Remember newly visible cards until the next explicit gesture. Folding
    // or filtering alone must never perform a database write.
    if (base.nodes.any((n) => !_points.containsKey(n.node.nodeId))) {
      _points.addAll(_service.missing(base, _points));
    }
    return _service.frame(base, _points, scale);
  }

  Set<String> get selection {
    if (_c.editor.multi) return _c.editor.nodeIds;
    return {if (_c.selected case final n?) n.nodeId};
  }

  Future<void> setFree(bool free, {double? compactWidth}) async {
    if (!ready || active == free || !_c.graph) return;
    cancel();
    if (free) {
      final base = _service.automatic(
        _c.projection,
        _c.folded,
        _c.orientation,
        compactWidth: _c.timeLanes ? null : compactWidth,
        timeLanes: _c.timeLanes,
      );
      _points.addAll(_service.missing(base, _points));
    }
    await _save(free: free);
  }

  Future<void> setLocked(Set<String> ids, bool lock) async {
    if (!active || !ready) return;
    final changes = {
      for (final id in ids)
        if (_points[id] case final p? when p.locked != lock)
          id: (x: p.x, y: p.y, locked: lock),
    };
    if (changes.isEmpty) return;
    cancel();
    await _save(free: true, changes: changes, label: lock ? '锁定位置' : '解锁位置');
  }

  bool begin(TreeDisplayNode node) {
    if (!active ||
        !ready ||
        dragging ||
        _c.editor.panning ||
        locked(node.nodeId)) {
      return false;
    }
    if (!_c.editor.multi) _c.select(node);
    final ids = selection.where((id) => !locked(id)).toSet();
    if (!ids.contains(node.nodeId)) return false;
    _grabbed = _points[node.nodeId]!;
    motion.value = CanvasMove(ids, 0, 0);
    return true;
  }

  void move(double dx, double dy) {
    final start = motion.value;
    if (start == null || !ready) return;
    final delta = CanvasMove(start.ids, dx, dy);
    motion.value = snapToGrid ? _service.snap(delta, _grabbed) : delta;
  }

  void cancel() {
    if (_c._disposed) return;
    motion.value = null;
    link.value = null;
  }

  Future<void> finish() async {
    final move = motion.value;
    if (!active ||
        !ready ||
        move == null ||
        _c.editor.dragCancelled ||
        (move.dx == 0 && move.dy == 0)) {
      cancel();
      return;
    }
    await _save(free: true, changes: move.apply(_points), label: '移动节点');
  }

  void forgetUndo() => _undo = null;

  Future<void> reverse() async {
    final undo = _undo;
    if (!active || !ready || undo == null) return;
    await _save(
      free: true,
      changes: undo.points,
      label: undo.label,
      redo: !undo.redo,
    );
  }

  Future<void> _save({
    required bool free,
    Map<String, CanvasPlacement> changes = const {},
    String? label,
    bool redo = false,
  }) async {
    final before = _board!;
    final previousEdit = _c.editor.receipt;
    final request = _request;
    final inverse = {for (final id in changes.keys) id: _points[id]!};
    _saving = true;
    _c._updateEditor();
    try {
      final saved = await _c.workspace.layouts.save(
        before,
        free: free,
        updates: {
          for (final entry in _points.entries)
            if (!before.positions.containsKey(entry.key))
              entry.key: entry.value,
          ...changes,
        },
      );
      if (_c._disposed) return;
      // A later switch of month or mode must never expose an older task
      // operation as the next Ctrl+Z after a successful layout gesture.
      if (label != null && identical(previousEdit, _c.editor.receipt)) {
        _c.editor.forgetTaskUndo();
      }
      if (_board != before) return;
      _board = saved;
      _points.addAll(changes);
      _undo = label == null
          ? null
          : (points: inverse, redo: redo, label: label);
      if (free != before.free) {
        if (!free && _c.editor.layoutOnly) _c.editor.resetTools();
        _c.cameras.remove(_c.perspective);
        _c.focusRequest++;
      }
    } catch (e) {
      if (_c._disposed || _board != before) return;
      error = e is DomainException ? e.message : '本次布局未保存';
    } finally {
      if (!_c._disposed && _request == request) {
        _saving = false;
        cancel();
        _c._updateEditor();
      }
    }
  }

  void dispose() {
    _request++;
    motion.dispose();
    link.dispose();
  }
}
