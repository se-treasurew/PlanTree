import 'package:material_ui/material_ui.dart';

import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/services/planning_projection_service.dart';
import '../../../domain/services/planning_trial.dart';
import '../../../domain/services/tree_graph_layout_service.dart';

/// Local view state. Selecting a record never changes a task and selecting a
/// task in another perspective reveals it even under a previously folded parent.
class PreviewController extends ChangeNotifier {
  PreviewController(PlanningSnapshot initial) {
    _replace(initial);
  }
  static const _project = PlanningProjectionService();
  late PlanningSnapshot data;
  late TreeProjection projection;
  late DateTime month;
  final _folded = {for (final p in TreePerspective.values) p: <String>{}};
  final Map<TreePerspective, Matrix4> cameras = {};
  TreePerspective perspective = TreePerspective.goal;
  TreeGraphOrientation orientation = TreeGraphOrientation.horizontal;
  bool graph = true;
  bool compactPhone = true;
  bool showHistory = true;
  int focusRequest = 0;
  String? _id;
  String? _lastGoal;
  String? _returnRecord;

  TreeDisplayNode? get selected => projection[_id];
  Set<String> get folded => _folded[perspective]!;
  bool get byTime => perspective == TreePerspective.time;
  String get monthKey => PeriodKeyUtils.formatMonthKey(month);
  bool get canStepBack => month.year > 1 || month.month > 1;
  bool get canStepForward => month.year < 9999 || month.month < 12;

  void _replace(PlanningSnapshot input) {
    data = input;
    for (final s in _folded.values) {
      s.clear();
    }
    cameras.clear();
    perspective = TreePerspective.goal;
    showHistory = true;
    month = DateTime(data.today.year, data.today.month);
    _lastGoal = null;
    _returnRecord = null;
    _id = input.history.isEmpty ? null : 'task:${input.history.last.taskId}';
    _build();
    _id ??= input.tasks.isEmpty ? null : 'task:${input.tasks.keys.first}';
    _reveal();
  }

  void load(PlanningSnapshot input) {
    _replace(input);
    notifyListeners();
  }

  void _build() {
    projection = byTime
        ? _project.time(data, month, showHistory: showHistory)
        : _project.goals(data);
  }

  void _reveal() {
    folded.removeAll(projection.ancestors(_id));
    focusRequest++;
  }

  void select(TreeDisplayNode node, {bool focus = false}) {
    _id = node.nodeId;
    _returnRecord = node.record?.id;
    if (focus) _reveal();
    notifyListeners();
  }

  void switchPerspective(TreePerspective value) {
    if (value == perspective) return;
    final old = selected;
    if (!byTime) _lastGoal = _id;
    final task = data.tasks[old?.taskId];
    perspective = value;
    if (byTime) {
      final record = task == null
          ? null
          : data
                .recordsFor(task.id)
                .where((r) => r.id == _returnRecord)
                .firstOrNull;
      if (record != null) showHistory = true;
      if (task != null) {
        month = _project.monthFor(
          task.granularity,
          record?.origin ?? task.periodKey,
          month,
        );
      }
      _id = record == null
          ? (task == null ? null : 'task:${task.id}')
          : 'record:${record.id}';
    } else {
      _returnRecord = old?.record?.id;
      _id = task == null ? _lastGoal : 'task:${task.id}';
    }
    _build();
    _reveal();
    notifyListeners();
  }

  void locate(TaskItem task, {PlanRecord? record}) {
    perspective = TreePerspective.time;
    if (record != null) showHistory = true;
    month = _project.monthFor(
      task.granularity,
      record?.origin ?? task.periodKey,
      month,
    );
    _returnRecord = record?.id;
    _id = record == null ? 'task:${task.id}' : 'record:${record.id}';
    _build();
    _reveal();
    notifyListeners();
  }

  void goToMonth(DateTime date) {
    month = DateTime(date.year, date.month);
    _build();
    // The same ISO week (and its tasks) can be visible in both months.
    // Keep the selection only while that exact occurrence is still present.
    if (selected == null) {
      _id = null;
      _returnRecord = null;
    }
    _reveal();
    notifyListeners();
  }

  void toggleHistory() {
    final old = selected;
    showHistory = !showHistory;
    if (!showHistory && old?.record != null) {
      locate(data.tasks[old!.taskId]!);
      return;
    }
    _build();
    _reveal();
    notifyListeners();
  }

  void toggleFold(TreeDisplayNode node) {
    if (!folded.remove(node.nodeId)) {
      folded.add(node.nodeId);
      if (projection.ancestors(_id).contains(node.nodeId)) {
        _id = node.nodeId;
        _returnRecord = null;
      }
    }
    notifyListeners();
  }

  void toggleMode() {
    graph = !graph;
    _reveal();
    notifyListeners();
  }

  void toggleOrientation({bool portrait = false}) {
    if (portrait && compactPhone) {
      compactPhone = false;
      orientation = TreeGraphOrientation.horizontal;
    } else if (portrait && orientation == TreeGraphOrientation.vertical) {
      compactPhone = true;
      orientation = TreeGraphOrientation.horizontal;
    } else {
      orientation = orientation == TreeGraphOrientation.horizontal
          ? TreeGraphOrientation.vertical
          : TreeGraphOrientation.horizontal;
    }
    cameras.clear();
    _reveal();
    notifyListeners();
  }

  void defer(TaskItem task, String key) {
    data = PlanningTrial.defer(data, task.id, key);
    locate(data.tasks[task.id]!);
  }

  void createGoal(String title) {
    data = PlanningTrial.addGoal(data, title);
    perspective = TreePerspective.goal;
    _id = 'goal:${data.goals.keys.last}';
    _returnRecord = null;
    _build();
    _reveal();
    notifyListeners();
  }

  void createTask({
    required String title,
    required Granularity scale,
    required String period,
    TreeDisplayNode? parent,
  }) {
    data = PlanningTrial.addTask(
      data,
      title: title,
      scale: scale,
      period: period,
      parentId: parent?.task?.id,
      goalId: parent?.goal?.id,
    );
    final created = data.tasks.values.last;
    if (byTime) {
      locate(created);
      return;
    }
    _returnRecord = null;
    _id = 'task:${created.id}';
    _build();
    _reveal();
    notifyListeners();
  }
}
