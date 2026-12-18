import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/period_key_utils.dart';
import '../../../domain/models/canvas_board.dart';
import '../../../domain/models/canvas_layer.dart';
import '../../../domain/models/domain_exception.dart';
import '../../../domain/models/granularity.dart';
import '../../../domain/models/plan_batch.dart';
import '../../../domain/models/planning_edit.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/models/schedule_overlap.dart';
import '../../../domain/models/task_item.dart';
import '../../../domain/repositories/planning_repository.dart';
import '../../../domain/services/canvas_layout_service.dart';
import '../../../domain/services/planning_branch_service.dart';
import '../../../domain/services/planning_filter_service.dart';
import '../../../domain/services/planning_parent_service.dart';
import '../../../domain/services/planning_projection_service.dart';
import '../../../domain/services/planning_trial.dart';
import '../../../domain/services/time_lane_service.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../widgets/task_workflow_helper.dart';

part 'workspace_editor.dart';
part 'workspace_layers.dart';
part 'workspace_layout.dart';
part 'workspace_tree_controller.dart';

/// Local view state. Selecting a record never changes a task and selecting a
/// task in another perspective reveals it even under a previously folded parent.
class PreviewController extends ChangeNotifier {
  PreviewController(
    PlanningSnapshot initial, {
    this.repository,
    this.synchronized = false,
  }) {
    _replace(initial);
  }
  final PlanningRepository? repository;
  final bool synchronized;
  PlanningSnapshot? _savedTrial;
  bool saving = false;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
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
  TaskItem? get _focusedTask => data.tasks[selected?.taskId];
  Set<String> get folded => _folded[perspective]!;
  bool get byTime => perspective == TreePerspective.time;
  String get sourceName => synchronized
      ? '同步演练'
      : data.isLocal
      ? '本机'
      : data.readOnly
      ? '只读'
      : '样例';
  String get sourceHint => synchronized
      ? '隔离演练 · 仅连接本机测试服务'
      : data.isLocal
      ? '仅保存在本机 · 未开启同步或提醒'
      : data.readOnly
      ? '备份只读 · 未写入本机任务库'
      : '样例演示 · 关闭后清空本次操作';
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
    if (projection['archive'] != null) folded.add('archive');
    _id ??= input.tasks.isEmpty ? null : 'task:${input.tasks.keys.first}';
    if (projection.ancestors(_id).contains('archive')) {
      _id = projection.roots.firstOrNull?.nodeId;
    }
    _reveal();
  }

  void load(PlanningSnapshot input) {
    if (_disposed) return;
    if (input.isLocal || input.readOnly) {
      if (data.isTrial) _savedTrial = data;
    } else {
      _savedTrial = null;
    }
    _replace(input);
    notifyListeners();
  }

  void openTrial() => load(_savedTrial ?? PlanningTrial.example());

  /// Refresh only after a committed write. Retain the current camera, view and
  /// collapsed branches, revealing the actual new parent of the selection.
  Future<void> saveLocal(
    Future<String?> Function(PlanningRepository) write, {
    bool showGoal = false,
  }) async {
    if (saving || !data.isLocal || repository == null) {
      throw StateError('Local workspace is unavailable');
    }
    saving = true;
    notifyListeners();
    try {
      final target = await write(repository!);
      final fresh = await _afterWrite();
      if (_disposed) return;
      data = fresh;
      _returnRecord = null;
      if (showGoal) perspective = TreePerspective.goal;
      _id = target;
      if (byTime && target != null && target.startsWith('task:')) {
        final task = data.tasks[target.substring(5)];
        if (task != null) {
          _focusPeriod(task, task.periodKey);
        }
      }
      _build();
      _reveal();
    } finally {
      saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<PlanningSnapshot> _afterWrite() => repository!.load();

  void _focusPeriod(TaskItem task, String period) {
    month = _project.monthFor(task.granularity, period, month);
  }

  /// Called during a widget update. Retain the current camera and active
  /// selection when a new snapshot arrives from the other window.
  void refresh(PlanningSnapshot snapshot) {
    if (_disposed || saving) return;
    data = snapshot;
    _build();
    if (_id != null && selected == null && _focusedTask == null) {
      _id = null;
      _returnRecord = null;
    }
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
    final task = _focusedTask;
    perspective = value;
    if (byTime) {
      final record = task == null ? null : _returnVisit(task.id);
      if (record != null) showHistory = true;
      if (task != null) {
        _focusPeriod(task, record?.origin ?? task.periodKey);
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

  PlanRecord? _returnVisit(String taskId) =>
      data.recordsFor(taskId).where((r) => r.id == _returnRecord).firstOrNull;

  void locate(TaskItem task, {PlanRecord? record}) {
    perspective = TreePerspective.time;
    if (record != null) showHistory = true;
    _focusPeriod(task, record?.origin ?? task.periodKey);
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
