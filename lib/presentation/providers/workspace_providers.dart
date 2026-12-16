import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/backup_file_service.dart';
import '../../core/platform/startup_launch_service.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_tree_node.dart';
import '../../domain/services/tree_graph_layout_service.dart';
import 'day_view_providers.dart';
import 'planning_providers.dart';
import 'repository_providers.dart';

enum TreeOverviewMode {
  graph('树形图'),
  list('列表');

  const TreeOverviewMode(this.label);
  final String label;
}

enum TreeOverviewFilter {
  all('全部节点'),
  todoOnly('仅待办'),
  linkedOnly('仅关联树'),
  deferred('本期顺延'),
  overdue('仅逾期');

  const TreeOverviewFilter(this.label);
  final String label;
}

class BackupOperationResult {
  const BackupOperationResult({
    required this.cancelled,
    required this.taskCount,
    this.filePath,
  });

  final bool cancelled;
  final int taskCount;
  final String? filePath;
}

class RelationDrawerTaskIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void open(String taskId) => state = taskId;

  void close() => state = null;
}

final relationDrawerTaskIdProvider =
    NotifierProvider<RelationDrawerTaskIdNotifier, String?>(
      RelationDrawerTaskIdNotifier.new,
    );

class TreeOverviewFilterNotifier extends Notifier<TreeOverviewFilter> {
  @override
  TreeOverviewFilter build() => TreeOverviewFilter.all;

  void select(TreeOverviewFilter filter) => state = filter;
}

final treeOverviewFilterProvider =
    NotifierProvider<TreeOverviewFilterNotifier, TreeOverviewFilter>(
      TreeOverviewFilterNotifier.new,
    );

/// Switching the period or a time-based filter reveals the matching branches.
/// Merely editing a task never resets a user's zoom or folds.
final treePeriodScopeProvider = Provider((ref) {
  final filter = ref.watch(treeOverviewFilterProvider);
  return switch (filter) {
    TreeOverviewFilter.deferred => (filter, ref.watch(selectedDateProvider)),
    TreeOverviewFilter.overdue => (filter, ref.watch(localCalendarDayProvider)),
    _ => null,
  };
});

class TreeOverviewModeNotifier extends Notifier<TreeOverviewMode> {
  @override
  TreeOverviewMode build() => TreeOverviewMode.graph;

  void select(TreeOverviewMode mode) => state = mode;
}

final treeOverviewModeProvider =
    NotifierProvider<TreeOverviewModeNotifier, TreeOverviewMode>(
      TreeOverviewModeNotifier.new,
    );

class TreeGraphOrientationNotifier extends Notifier<TreeGraphOrientation> {
  @override
  TreeGraphOrientation build() => TreeGraphOrientation.horizontal;

  void toggle() {
    state = state == TreeGraphOrientation.horizontal
        ? TreeGraphOrientation.vertical
        : TreeGraphOrientation.horizontal;
  }

  void select(TreeGraphOrientation orientation) => state = orientation;
}

final treeGraphOrientationProvider =
    NotifierProvider<TreeGraphOrientationNotifier, TreeGraphOrientation>(
      TreeGraphOrientationNotifier.new,
    );

class CollapsedTreeNodeIdsNotifier extends Notifier<Set<String>> {
  // Filtering should reveal matches without losing the user's normal folds.
  Set<String> _standardFolds = const {};

  @override
  Set<String> build() =>
      ref.watch(treePeriodScopeProvider) == null ? _standardFolds : const {};

  void _set(Set<String> ids) {
    if (ref.read(treePeriodScopeProvider) == null) _standardFolds = ids;
    state = ids;
  }

  void toggle(String taskId) {
    final Set<String> next = Set<String>.of(state);
    if (!next.remove(taskId)) {
      next.add(taskId);
    }
    _set(Set<String>.unmodifiable(next));
  }

  void expand(String taskId) {
    if (!state.contains(taskId)) {
      return;
    }
    final Set<String> next = Set<String>.of(state)..remove(taskId);
    _set(Set<String>.unmodifiable(next));
  }

  void expandAll() => _set(const <String>{});

  void collapseAll(Iterable<String> parentIds) {
    _set(Set<String>.unmodifiable(parentIds));
  }
}

final collapsedTreeNodeIdsProvider =
    NotifierProvider<CollapsedTreeNodeIdsNotifier, Set<String>>(
      CollapsedTreeNodeIdsNotifier.new,
    );

final treeGraphLayoutServiceProvider = Provider<TreeGraphLayoutService>(
  (Ref ref) => const TreeGraphLayoutService(),
);

final backupFileServiceProvider = Provider<BackupFileService>(
  (Ref ref) => const FileSelectorBackupFileService(),
);

final startupLaunchServiceProvider = Provider<StartupLaunchService>(
  (Ref ref) => NoopStartupLaunchService(),
);

final taskForestProvider = Provider<List<TaskTreeNode>>((Ref ref) {
  final List<TaskItem> liveTasks =
      ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];
  final AppSettings settings =
      ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
  return ref
      .watch(taskRelationServiceProvider)
      .buildForest(liveTasks: liveTasks, settings: settings);
});

final focusedRelationTreeProvider = Provider<TaskRelationTree?>((Ref ref) {
  final String? focusId = ref.watch(relationDrawerTaskIdProvider);
  if (focusId == null) {
    return null;
  }
  final List<TaskItem> liveTasks =
      ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];
  final AppSettings settings =
      ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
  try {
    return ref
        .watch(taskRelationServiceProvider)
        .buildRelationTree(
          focusTaskId: focusId,
          liveTasks: liveTasks,
          settings: settings,
        );
  } on TaskNotFoundException {
    return null;
  }
});

/// Controller for view visibility toggles and `file_selector`-backed JSON
/// export / empty-DB restore.
class SettingsActionsController {
  const SettingsActionsController(this._ref);

  final Ref _ref;

  Future<AppSettings> setViewEnabled(Granularity granularity, bool enabled) {
    return _ref
        .read(settingsRepositoryProvider)
        .setViewEnabled(granularity, enabled);
  }

  Future<AppSettings> setDayTimelineEnabled(bool enabled) {
    return _ref.read(settingsRepositoryProvider).setDayTimelineEnabled(enabled);
  }

  Future<AppSettings> setTimelineZoomPanEnabled(bool enabled) {
    return _ref
        .read(settingsRepositoryProvider)
        .setTimelineZoomPanEnabled(enabled);
  }

  Future<AppSettings> setTimelineDragLockThresholdPercent(int percent) {
    return _ref
        .read(settingsRepositoryProvider)
        .setTimelineDragLockThresholdPercent(percent);
  }

  Future<AppSettings> setWindowCloseBehavior(WindowCloseBehavior behavior) {
    return _ref
        .read(settingsRepositoryProvider)
        .setWindowCloseBehavior(behavior);
  }

  Future<AppSettings> setDesktopNoteEnabled(bool enabled) {
    return _ref.read(settingsRepositoryProvider).setDesktopNoteEnabled(enabled);
  }

  /// Registers or removes the OS login autostart entry (`--minimized`) first,
  /// persisting `launch_at_startup_enabled` only when the OS change succeeds.
  Future<AppSettings> setLaunchAtStartupEnabled(bool enabled) async {
    final StartupLaunchService startupService = _ref.read(
      startupLaunchServiceProvider,
    );
    await startupService.setEnabled(enabled);
    return _ref
        .read(settingsRepositoryProvider)
        .setLaunchAtStartupEnabled(enabled);
  }

  Future<BackupOperationResult> exportJsonBackup() async {
    final DateTime now = _ref.read(localClockProvider)();
    final String stamp = PeriodKeyUtils.formatDayKey(now).replaceAll('-', '');
    final BackupFileService fileService = _ref.read(backupFileServiceProvider);

    final String? savePath = await fileService.pickSaveJsonPath(
      suggestedFileName: 'plantree_backup_$stamp.json',
    );
    if (savePath == null || savePath.trim().isEmpty) {
      return const BackupOperationResult(cancelled: true, taskCount: 0);
    }

    final planning = _ref.read(planningRepositoryProvider);
    final Map<String, dynamic> payload =
        await (planning?.exportBackup() ??
            _ref.read(taskRepositoryProvider).exportBackupPayload());
    final List<dynamic> tasks = payload['tasks'] as List<dynamic>;
    final String prettyJson = const JsonEncoder.withIndent('  ')
        .convert(payload);
    await fileService.writeUtf8File(savePath, prettyJson);

    return BackupOperationResult(
      cancelled: false,
      taskCount: tasks.length,
      filePath: savePath,
    );
  }

  Future<BackupOperationResult> restoreJsonBackup() async {
    final BackupFileService fileService = _ref.read(backupFileServiceProvider);
    final String? openPath = await fileService.pickOpenJsonPath();
    if (openPath == null || openPath.trim().isEmpty) {
      return const BackupOperationResult(cancelled: true, taskCount: 0);
    }

    final String rawText = await fileService.readUtf8File(openPath);
    final Object? decoded;
    try {
      decoded = jsonDecode(rawText);
    } on FormatException catch (e) {
      throw BackupValidationException('JSON 语法无效：${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupValidationException('备份顶层必须是 JSON 对象。');
    }

    final planning = _ref.read(planningRepositoryProvider);
    final int count =
        await (planning?.restore(decoded) ??
            _ref
                .read(taskRepositoryProvider)
                .restoreFromBackupPayload(decoded));
    return BackupOperationResult(
      cancelled: false,
      taskCount: count,
      filePath: openPath,
    );
  }
}

final settingsActionsProvider = Provider<SettingsActionsController>(
  (Ref ref) => SettingsActionsController(ref),
);
