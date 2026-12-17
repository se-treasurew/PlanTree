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
    String? taskId,
    PlanRecord? visit,
  }) : super(repository: workspace) {
    month = DateTime(anchor.year, anchor.month);
    final task = data.tasks[taskId];
    if (task == null) {
      _id = null;
    } else if (visit != null && visit.taskId == task.id) {
      locate(task, record: visit);
    } else {
      select(projection['task:${task.id}']!, focus: true);
    }
  }

  late final editor = WorkspaceEditor(this);
  late final layout = WorkspaceLayout(this);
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
  final _filteredFolds = <String>{};
  String? _temporary;

  @override
  TaskItem? get _focusedTask {
    final id = _id;
    if (filter != PlanningFilter.all && id != null && id.startsWith('task:')) {
      return data.tasks[id.substring(5)];
    }
    return super._focusedTask;
  }

  bool get selectionHidden => selected == null && _focusedTask != null;
  bool get temporarilyShown => _temporary != null;

  void toggleTemporary() {
    final task = _focusedTask;
    if (_temporary != null) {
      _temporary = null;
    } else if (task != null) {
      _temporary = task.id;
      if (byTime) {
        month = PreviewController._project.monthFor(
          task.granularity,
          task.periodKey,
          month,
        );
      }
    }
    _build();
    _reveal();
    notifyListeners();
  }

  @override
  String get sourceHint => layout.active
      ? byTime
            ? '拖动卡片调位置，按周期连线。可在任务菜单中搜索上级。'
            : '拖动卡片调位置，拖动左侧连接点更换上级，点击连接点搜索上级。'
      : byTime
      ? '拖动待办到另一个周期或顶部改期栏。改期保留上级，历史安排只读。'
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
  void goToMonth(DateTime date) {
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
    _temporary = null;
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
    _subscribe(include ? monthKey : null);
    final source = byTime
        ? service.time(
            data,
            month,
            showHistory: include,
            records: [
              ..._visible,
              if (loading &&
                  _pinned != null &&
                  !_visible.any((v) => v.id == _pinned!.id))
                _pinned!,
            ],
          )
        : service.goals(data);
    final result = const PlanningFilterService().apply(
      source,
      data,
      filter,
      date: anchor,
      revealTaskId: _temporary,
    );
    projection = result.tree;
    if (layout.link.value != null) layout.cancel();
    layout.attach();
    editor.reconcile();
    matches = result.taskIds;
    if (_temporary != null &&
        (matches.contains(_temporary) ||
            projection['task:$_temporary'] == null)) {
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
    super.toggleMode();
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
    final keys = const PlanningProjectionService().periodsForMonth(month);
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
