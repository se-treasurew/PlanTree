part of 'preview_controller.dart';

/// Only choices survive navigation, never a snapshot, camera or subscription.
class WorkspaceLayerSession {
  final _hidden = <TreePerspective, Set<CanvasLayer>>{};
  final _maps = <TreePerspective, bool>{};
  bool _history = false;
  bool _onlyMonth = true;
  bool _keepParents = true;
}

class WorkspaceLayers {
  WorkspaceLayers(this._c);

  final WorkspaceTreeController _c;
  Map<TreePerspective, Set<CanvasLayer>> get _hidden => _c._session._hidden;
  Map<TreePerspective, bool> get _maps => _c._session._maps;
  Set<String> _crossPeriod = const {};
  ForestLayout<TreeDisplayNode>? _cached;
  ForestLayout<TreeDisplayNode>? _display;

  Set<CanvasLayer> get _options => _hidden[_c.perspective] ?? const {};
  Set<CanvasLayer> get hidden => _c.graph ? _options : const {};
  bool get hasTaskPreferences => _options.any((l) => l.hidesTasks);
  bool get hidesTasks => _c.graph && hasTaskPreferences;
  bool get showGrid => _c.layout.snapToGrid && shows(CanvasLayer.guides);
  bool get customized => hidden.isNotEmpty || (_c.byTime && _c.showHistory);

  bool shows(CanvasLayer layer) =>
      layer == CanvasLayer.history ? _c.showHistory : !hidden.contains(layer);

  bool crossPeriod(TreeDisplayNode node) =>
      shows(CanvasLayer.crossPeriod) && _crossPeriod.contains(node.nodeId);

  bool contextOnly(TreeDisplayNode node) =>
      (hidesTasks || _c.timeLanes) &&
      node.task != null &&
      node.nodeId != _c._temporary &&
      !_c.matches.contains(node.taskId);

  bool? get mapOpen => _maps[_c.perspective];

  void setMap(bool? open) {
    if (open == null) {
      _maps.remove(_c.perspective);
    } else {
      _maps[_c.perspective] = open;
    }
    _c._updateEditor();
  }

  void toggle(CanvasLayer layer) {
    if (!_c.graph || _c.saving) return;
    if (layer == CanvasLayer.history) {
      if (_c.byTime) _c.toggleHistory();
      return;
    }
    final next = {...hidden};
    if (!next.remove(layer)) next.add(layer);
    _hidden[_c.perspective] = Set.unmodifiable(next);
    _changed(rebuild: layer.hidesTasks);
  }

  void reset() {
    final rebuild = hidesTasks || (_c.byTime && _c.showHistory);
    _hidden.remove(_c.perspective);
    if (_c.byTime) _c.showHistory = false;
    _changed(rebuild: rebuild);
  }

  void _changed({required bool rebuild}) {
    _cached = null;
    _display = null;
    if (rebuild) {
      _c.layout.cancel();
      _c._temporary = null;
      _c._build();
      if (_c.selected == null && _c._id?.startsWith('record:') == true) {
        _c._id = null;
        _c._returnRecord = null;
        _c._pinned = null;
      }
    }
    _c._updateEditor();
  }

  /// Resolve attribution once per snapshot, never once per zoom frame.
  void refresh() {
    _cached = null;
    _display = null;
    if (_c.byTime) _c._session._history = _c.showHistory;
    const parents = PlanningParentService();
    _crossPeriod = {
      for (final node in _c.projection.nodes)
        if (node.task case final task? when task.parentId != null)
          if (parents.isCrossPeriod(
            _c.data,
            task.parent,
            task.granularity,
            task.periodKey,
          ))
            node.nodeId,
    };
  }

  /// Both graphs connect actual task relationships. Hiding a connector
  /// never changes the attribution.
  ForestLayout<TreeDisplayNode> display(ForestLayout<TreeDisplayNode> base) {
    final cross = !shows(CanvasLayer.crossPeriod);
    final history = _c.byTime && !shows(CanvasLayer.historyLinks);
    final links = shows(CanvasLayer.links);
    if (links && !cross && !history) return base;
    if (_cached == base) return _display!;
    _cached = base;
    return _display = ForestLayout(
      nodes: base.nodes,
      edges: [
        if (links)
          for (final edge in base.edges)
            if (!(cross && _crossPeriod.contains(edge.toTaskId)) &&
                !(history && _c.projection[edge.toTaskId]?.record != null))
              edge,
      ],
      canvasWidth: base.canvasWidth,
      canvasHeight: base.canvasHeight,
      orientation: base.orientation,
    );
  }
}
