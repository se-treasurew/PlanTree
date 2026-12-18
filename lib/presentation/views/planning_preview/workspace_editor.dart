part of 'preview_controller.dart';

/// Display IDs let a free-layout selection include goals or a calendar header.
/// Only a selection composed entirely of current tasks can edit task data.
class WorkspaceEditor {
  WorkspaceEditor(this._c);

  final WorkspaceTreeController _c;
  final focus = FocusNode(debugLabel: 'Planning canvas');
  final _ids = <String>{};
  Set<String> get nodeIds => Set.unmodifiable(_ids);
  bool accepts(TreeDisplayNode node) =>
      (node.task != null || _c.layout.active) && !_c.layers.contextOnly(node);
  bool get layoutOnly => _ids.any((id) => _c.projection[id]?.task == null);
  Set<String> get taskIds => layoutOnly
      ? const {}
      : {for (final id in _ids) _c.projection[id]!.task!.id};
  int get count => _ids.length;
  String? _anchor;
  bool multi = false;
  bool panning = false;
  bool dragCancelled = false;
  bool get suppressCardTap => _c.layout.active && dragCancelled;

  void endCanvasGesture() {
    // Tap recognizers can resolve after the last pointer-up reaches the
    // canvas. A second finger must not open, fold or select another card.
    if (suppressCardTap) scheduleMicrotask(() => dragCancelled = false);
  }

  bool get desktopSelecting => multi && !panning;
  bool selected(TreeDisplayNode node) =>
      multi ? _ids.contains(node.nodeId) : _c.selected?.nodeId == node.nodeId;

  TreeDisplayNode? editing;
  PlanReceipt? receipt;
  bool redo = false;
  bool get canReverse =>
      !_c.layout._saving && (_c.layout.canReverse || receipt != null);
  bool get willRedo => _c.layout.canReverse ? _c.layout.redo : redo;

  void _update() => _c._updateEditor();

  void resetTools() {
    _c.layout.cancel();
    multi = false;
    _lastTap = null;
    panning = false;
    editing = null;
    _anchor = null;
    _ids.clear();
  }

  void toggle({TreeDisplayNode? initial}) {
    final enable = !multi;
    resetTools();
    multi = enable;
    if (multi && initial != null && accepts(initial)) {
      _ids.add(initial.nodeId);
      _anchor = initial.nodeId;
    }
    if (_c.graph) focus.requestFocus();
    _update();
  }

  void setPan(bool value) {
    if (panning == value) return;
    if (value) _c.layout.cancel();
    panning = value;
    _update();
  }

  void reconcile() {
    bool visible(String id) =>
        _c.projection[id] != null &&
        !_c.projection.ancestors(id).any(_c.folded.contains);
    _ids.removeWhere(
      (id) => !visible(id) || _c.layers.contextOnly(_c.projection[id]!),
    );
    if (!_c.layout.active && layoutOnly) _ids.clear();
    if (_c.layout.motion.value?.ids.any((id) => !visible(id)) == true) {
      _c.layout.cancel();
    }
    if (!_ids.contains(_anchor)) _anchor = null;
    if (editing case final edit?) {
      if (!visible(edit.nodeId)) editing = null;
    }
  }

  void pick(TreeDisplayNode node, {bool range = false}) {
    if (!accepts(node)) return;
    final id = node.nodeId;
    if (!multi) {
      multi = true;
      if (_c.selected case final selected? when accepts(selected)) {
        _anchor = selected.nodeId;
        _ids.add(selected.nodeId);
      }
    }
    final start = _anchor;
    if (range && start != null) {
      final rows = [
        for (final row in _c.projection.rows(_c.folded))
          if (accepts(row.node)) row.node.nodeId,
      ];
      final a = rows.indexOf(start);
      final b = rows.indexOf(id);
      if (a >= 0 && b >= 0) {
        _ids.addAll(rows.getRange(a < b ? a : b, (a < b ? b : a) + 1));
        _update();
        return;
      }
    }
    if (!_ids.add(id)) _ids.remove(id);
    _anchor = _ids.contains(id) ? id : _ids.lastOrNull;
    _update();
  }

  void box(Iterable<String> hit, {bool toggle = false, bool extend = false}) {
    if (!multi) return;
    if (!toggle && !extend) _ids.clear();
    for (final id in hit) {
      if (toggle && _ids.remove(id)) continue;
      final node = _c.projection[id];
      if (node != null && accepts(node)) _ids.add(id);
    }
    _anchor = _ids.lastOrNull;
    _update();
  }

  (TreePerspective, bool, String)? _lastTap;
  final _interval = Stopwatch();
  bool doubleClick(String id) {
    final target = (_c.perspective, _c.graph, id);
    final double = _lastTap == target && _interval.elapsedMilliseconds <= 320;
    _lastTap = double ? null : target;
    _interval
      ..reset()
      ..start();
    return double;
  }

  void rename(TreeDisplayNode node) {
    if (multi || (node.task == null && node.goal == null)) return;
    _c.cameras.remove(_c.perspective);
    editing = node;
    _c.select(node, focus: true);
  }

  void clearSelection() {
    _c._id = null;
    _c._returnRecord = null;
    _c._pinned = null;
    _update();
  }

  void cancelRename() {
    editing = null;
    if (_c.graph) focus.requestFocus();
    _update();
  }

  int? searchRequest;

  void reveal(String id) {
    resetTools();
    _c._temporary = id.startsWith('task:') && _c.layers.hidesTasks ? id : null;
    _c.filter = PlanningFilter.all;
    _c._pinned = null;
    _c._returnRecord = null;
    _c._id = id;
    if (id.startsWith('goal:')) _c.perspective = TreePerspective.goal;
    _c.cameras.remove(_c.perspective);
    if (_c.byTime && id.startsWith('task:')) {
      final task = _c.data.tasks[id.substring(5)];
      if (task != null) {
        _c._focusPeriod(task, task.periodKey);
      }
    }
    _c._build();
    _c._reveal();
    searchRequest = _c.focusRequest;
    _update();
  }

  /// A successful write invalidates the previous undo/redo capability.
  /// Cancelling or failing a preview leaves it and the selection intact.
  void afterWrite() {
    _c.layout.forgetUndo();
    forgetTaskUndo();
    resetTools();
  }

  void forgetTaskUndo() {
    receipt = null;
    redo = false;
  }

  void remember(PlanReceipt? value, {bool replay = false}) {
    if (_c._disposed) return;
    receipt = value;
    redo = replay;
    _update();
  }

  Future<void> execute(
    PlanningEdit edit, {
    List<ScheduleOverlapApproval> approvals = const [],
    bool showGoal = false,
  }) async {
    PlanReceipt? result;
    await _c.saveLocal((_) async {
      result = await _c.workspace.applyEdit(edit, approvals: approvals);
      return result?.rootKey;
    }, showGoal: showGoal);
    remember(result);
  }

  Future<void> saveTitle(String title) async {
    final input = editing;
    if (input == null) return;
    final value = title.trim();
    if (value == input.title) return cancelRename();
    await editContent(input, (
      title: value,
      note: input.task?.note ?? input.goal?.note,
      color: input.task?.color ?? input.goal?.color,
    ));
  }

  Future<void> editContent(TreeDisplayNode node, EditContent content) async {
    final task = node.task;
    final goal = node.goal;
    if (node.title == content.title.trim() &&
        (task?.note ?? goal?.note) == content.note &&
        (task?.color ?? goal?.color) == content.color) {
      return;
    }
    if (goal != null) {
      PlanReceipt? result;
      await _c.saveLocal((_) async {
        result = await _c.workspace.editGoal(goal, content);
        return node.nodeId;
      });
      remember(result);
    } else if (task != null) {
      if (!const PlanningBranchService().sameVersion(
        _c.data.tasks[task.id],
        task,
      )) {
        throw const DomainValidationException('任务已变化，请重新打开编辑。');
      }
      await execute(PlanningEdit.content(_c.data, task.id, content));
    }
  }

  Future<void> reverse(
    PlanReceipt previous,
    List<ScheduleOverlapApproval> approvals,
  ) async {
    if (!identical(receipt, previous)) return;
    final replay = !redo;
    PlanReceipt? inverse;
    await _c.saveLocal((_) async {
      inverse = await _c.workspace.reverse(previous, approvals: approvals);
      return previous.rootKey;
    });
    remember(inverse, replay: replay);
  }

  void dispose() => focus.dispose();
}
