part of 'preview_controller.dart';

/// The preview and the live app share selection, cameras and edit workflows.
/// Only the live workspace subscribes to a window of historical occurrences.
class WorkspaceTreeController extends PreviewController {
  WorkspaceTreeController(
    super.initial, {
    required this.workspace,
    required this.anchor,
    required this.openCalendar,
    required this.openClassic,
    required this.openSettings,
    WorkspaceLayerSession? layerSession,
    String? taskId,
    PlanRecord? visit,
  }) : _session = layerSession ?? WorkspaceLayerSession(),
       super(repository: workspace) {
    showHistory = _session._history;
    month = DateTime(anchor.year, anchor.month);
    final task = data.tasks[taskId];
    if (task == null) {
      _id = null;
    } else if (visit != null && visit.taskId == task.id) {
      locate(task, record: visit);
    } else if (projection['task:${task.id}'] == null) {
      editor.reveal('task:${task.id}');
    } else {
      select(projection['task:${task.id}']!, focus: true);
    }
  }

  final WorkspaceLayerSession _session;
  late final editor = WorkspaceEditor(this);
  late final layout = WorkspaceLayout(this);
  late final layers = WorkspaceLayers(this);
  void _updateEditor() {
    if (!_disposed) notifyListeners();
  }

  final PlanningWorkspaceRepository workspace;
  final ValueChanged<TaskItem> openCalendar;
  final VoidCallback openClassic;
  final VoidCallback openSettings;
  final draggingTime = ValueNotifier<TaskItem?>(null);

  void endTimeDrag(TaskItem task) {
    // A sync can rebuild the source with a new object before pointer-up.
    if (!_disposed && draggingTime.value?.id == task.id) {
      draggingTime.value = null;
    }
  }

  DateTime anchor;
  PlanningFilter filter = PlanningFilter.all;
  Set<String> matches = const {};
  String? _subscribedMonth;
  StreamSubscription<List<PlanRecord>>? _visits;
  List<PlanRecord> _visible = const [];
  PlanRecord? _pinned;
  bool loading = false;
  bool historyError = false;
  bool get timeLanes => byTime && graph;
  bool get onlyMonth => _session._onlyMonth;
  bool get keepParents => _session._keepParents;
  int references = 0;
  int closedArrangements = 0;
  Map<Granularity, int> laneCounts = const {};

  // The inspector and the canvas shortcut share a single revision lookup.
  // Do not accumulate past selections or reuse a read after an edit.
  (String, String?)? _historyKey;
  Future<PlanningSnapshot>? _historyRead;

  Future<PlanningSnapshot> selectionHistory(
    TaskItem task, {
    bool retry = false,
  }) {
    final key = (task.id, task.planRevisionId);
    if (_historyKey != key || retry) {
      _historyKey = key;
      _historyRead = workspace.loadHistory(task.id);
    }
    return _historyRead!;
  }

  void setTimeScope({bool? onlyMonth, bool? keepParents}) {
    if (!timeLanes || saving || layout.dragging) return;
    _session._onlyMonth = onlyMonth ?? this.onlyMonth;
    _session._keepParents = keepParents ?? this.keepParents;
    _temporary = null;
    _build();
    if (selected == null) {
      _id = null;
      _pinned = null;
      _returnRecord = null;
    }
    _reveal();
    notifyListeners();
  }

  @override
  void _focusPeriod(TaskItem task, String period) {
    super._focusPeriod(task, period);
    // An annual task has no single owning month. Explicit search, creation,
    // and calendar navigation must still be able to reveal it.
    if (timeLanes && task.granularity == Granularity.year) {
      _session._onlyMonth = false;
    }
  }

  final _filteredFolds = <String>{};
  // A temporary reveal is scoped to one display occurrence, never every
  // historical visit of the same task.
  String? _temporary;

  @override
  TaskItem? get _focusedTask {
    final id = _id;
    if ((filter != PlanningFilter.all || layers.hidesTasks) &&
        id != null &&
        id.startsWith('task:')) {
      return data.tasks[id.substring(5)];
    }
    return super._focusedTask;
  }

  bool get selectionHidden => selected == null && _focusedTask != null;
  bool get temporarilyShown => _temporary != null;
  String get hiddenLabel => !temporarilyShown
      ? '所选任务已隐藏 · 临时显示'
      : layers.hidesTasks && filter == PlanningFilter.all
      ? '临时显示中 · 恢复图层'
      : '临时显示中 · 恢复筛选';

  void toggleTemporary() {
    final task = _focusedTask;
    if (_temporary != null) {
      _temporary = null;
    } else if (task != null) {
      _temporary = 'task:${task.id}';
      if (byTime) {
        month = PreviewController._project.monthFor(
          task.granularity,
          task.periodKey,
          month,
        );
      }
    }
    _build();
    if (selected == null && _id?.startsWith('record:') == true) {
      _id = null;
      _returnRecord = null;
      _pinned = null;
    }
    _reveal();
    notifyListeners();
  }

  @override
  String get sourceHint => layout.active
      ? byTime
            ? '拖动只调整位置，连线表示任务上下级。可在任务菜单中搜索上级。'
            : '拖动卡片调位置，拖动左侧连接点更换上级，点击连接点搜索上级。'
      : byTime
      ? '拖到同列任务或顶部改期栏可改期，保留上级。历史安排只读。'
      : '拖动任务可更换上级，任务和下级的时间保持不变。';

  @override
  Set<String> get folded =>
      filter == PlanningFilter.all ? super.folded : _filteredFolds;

  @override
  Future<PlanningSnapshot> _afterWrite() {
    editor.afterWrite();
    return workspace.loadCurrent();
  }

  @override
  void toggleFold(TreeDisplayNode node) {
    super.toggleFold(node);
    editor.reconcile();
  }

  void setFilter(PlanningFilter next, {DateTime? date}) {
    if (date != null) {
      anchor = date;
      if (byTime) month = DateTime(date.year, date.month);
    }
    if (selected?.record case final record?) {
      _id = 'task:${record.taskId}';
      _returnRecord = null;
      _pinned = null;
    }
    _temporary = null;
    filter = next;
    _filteredFolds.clear();
    _build();
    if (selected == null && _focusedTask == null) _id = null;
    _reveal();
    notifyListeners();
  }

  @override
  void switchPerspective(TreePerspective value) {
    // Filters follow a selected task across perspectives. A layer-only peek
    // belongs to the drawing where it was requested.
    if (value != perspective && filter == PlanningFilter.all) _temporary = null;
    super.switchPerspective(value);
  }

  @override
  void goToMonth(DateTime date) {
    if (timeLanes) _session._onlyMonth = true;
    if (filter == PlanningFilter.deferred) {
      anchor = DateTime(
        date.year,
        date.month,
        anchor.day.clamp(1, DateTime(date.year, date.month + 1, 0).day),
      );
    }
    _temporary = null;
    super.goToMonth(date);
  }

  @override
  void locate(TaskItem task, {PlanRecord? record}) {
    final hidden = graph ? _session._hidden[TreePerspective.time] : null;
    _temporary =
        hidden == null ||
            const PlanningFilterService().visibleInLayers(task, data, hidden)
        ? null
        : record == null
        ? 'task:${task.id}'
        : 'record:${record.id}';
    filter = PlanningFilter.all;
    _pinned = record;
    super.locate(task, record: record);
  }

  @override
  void select(TreeDisplayNode node, {bool focus = false}) {
    _pinned = node.record;
    super.select(node, focus: focus);
  }

  @override
  PlanRecord? _returnVisit(String taskId) =>
      _pinned?.taskId == taskId && _pinned?.id == _returnRecord
      ? _pinned
      : null;

  @override
  void _build() {
    const service = PlanningProjectionService();
    final include = byTime && showHistory && filter == PlanningFilter.all;
    final allPeriods = timeLanes && !onlyMonth;
    _subscribe(
      !include
          ? null
          : allPeriods
          ? '*'
          : monthKey,
    );
    final records =
        loading && _pinned != null && !_visible.any((v) => v.id == _pinned!.id)
        ? [..._visible, _pinned!]
        : _visible;
    final lanes = timeLanes
        ? const TimeLaneService().build(
            data,
            month: month,
            onlyMonth: onlyMonth,
            keepParents: keepParents,
            history: records,
          )
        : null;
    final source =
        lanes?.tree ??
        (byTime
            ? service.time(data, month, showHistory: include, records: records)
            : service.goals(data));
    final reveal = source[_temporary];
    final result = const PlanningFilterService().apply(
      source,
      data,
      filter,
      date: anchor,
      revealTaskId: reveal?.task?.id,
      revealRecordId: reveal?.record?.id,
      hidden: layers.hidden,
      references: lanes?.references ?? const {},
    );
    projection = result.tree;
    matches = result.taskIds;
    references = closedArrangements = 0;
    if (lanes != null) {
      final counts = <Granularity, int>{};
      for (final node in projection.nodes) {
        if (node.record != null) {
          closedArrangements++;
        } else if (matches.contains(node.taskId)) {
          counts.update(node.scale!, (n) => n + 1, ifAbsent: () => 1);
        } else if (node.nodeId != _temporary) {
          references++;
        }
      }
      laneCounts = Map.unmodifiable(counts);
    }
    layers.refresh();
    if (layout.link.value != null) layout.cancel();
    layout.attach();
    editor.reconcile();
    if (reveal == null ||
        matches.contains(reveal.task?.id) ||
        projection[_temporary] == null) {
      _temporary = null;
    }
  }

  void pauseHistory() {
    editor.resetTools();
    layout.cancel();
    _subscribe(null);
  }

  @override
  void toggleMode() {
    layout.cancel();
    if (editor.layoutOnly) editor.resetTools();
    graph = !graph;
    if (byTime || layers.hasTaskPreferences) {
      if (timeLanes &&
          selected?.scale == Granularity.year &&
          selected?.taskId != null) {
        _session._onlyMonth = false;
      }
      _build();
      if (selected == null) _id = null;
    }
    _reveal();
    notifyListeners();
  }

  void retryHistory() {
    _subscribedMonth = null;
    _build();
    notifyListeners();
  }

  void _subscribe(String? key) {
    if (key == _subscribedMonth) return;
    _subscribedMonth = key;
    unawaited(_visits?.cancel());
    _visible = const [];
    historyError = false;
    loading = key != null;
    if (key == null) return;
    final keys = key == '*'
        ? null
        : const PlanningProjectionService().periodsForMonth(month);
    _visits = workspace
        .watchPeriods(keys)
        .listen(
          (records) {
            if (_disposed || key != _subscribedMonth) return;
            _visible = records;
            loading = false;
            historyError = false;
            _build();
            if (selected == null && _id?.startsWith('record:') == true) {
              _id = null;
              _pinned = null;
            }
            notifyListeners();
          },
          onError: (Object _) {
            if (_disposed || key != _subscribedMonth) return;
            historyError = true;
            loading = false;
            notifyListeners();
          },
        );
  }

  @override
  void dispose() {
    unawaited(_visits?.cancel());
    layout.dispose();
    editor.dispose();
    draggingTime.dispose();
    super.dispose();
  }
}
