import '../../core/utils/minute_utils.dart';
import '../models/domain_exception.dart';
import '../models/granularity.dart';
import '../models/task_color.dart';
import '../models/task_item.dart';
import '../models/task_status.dart';

/// Pure-Dart versioned JSON backup serializer and strict restore validator.
///
/// Format: `{ "format_version": 1, "tasks": [...] }`.
/// - Includes soft-deleted records with original IDs and audit timestamps.
/// - Excludes local-only `notified_at` and `app_settings`.
/// - Returns validated tasks sorted by `granularity DESC` (`YEAR -> MONTH ->
///   WEEK -> DAY`) so FK-checked SQLite inserts always write parents first.
class BackupValidatorService {
  const BackupValidatorService();

  static const int currentFormatVersion = 1;

  Map<String, dynamic> serializeBackup(List<TaskItem> allTasks) {
    return <String, dynamic>{
      'format_version': currentFormatVersion,
      'tasks': serializeTasks(allTasks),
    };
  }

  List<Map<String, dynamic>> serializeTasks(
    Iterable<TaskItem> allTasks, {
    bool planning = false,
  }) {
    final List<TaskItem> ordered = List<TaskItem>.of(allTasks)
      ..sort(_compareForRestoreInsert);
    if (!planning &&
        ordered.any(
          (task) =>
              task.goalId != null ||
              task.planRevisionId != null ||
              task.isArchived,
        )) {
      throw const BackupValidationException('规划数据需要使用新版备份格式。');
    }
    return ordered.map((task) => _taskToJson(task, planning)).toList();
  }

  /// Validates [payload] strictly and returns tasks sorted in FK-safe
  /// `granularity DESC` insertion order with `notifiedAtUtcMs` set to `null`.
  List<TaskItem> parseAndValidateForRestore(Map<String, dynamic> payload) {
    final Object? version = payload['format_version'];
    if (version is! int) {
      throw const BackupValidationException('备份缺少合法整数格式的 format_version 字段。');
    }
    if (version != currentFormatVersion) {
      throw BackupValidationException(
        '不支持的备份格式版本：$version（当前仅支持版本 $currentFormatVersion）。',
      );
    }

    if (payload.containsKey('goals') || payload.containsKey('plan_events')) {
      throw const BackupValidationException('版本 1 不能携带长期目标或历史。');
    }
    return parseTaskRows(payload['tasks']);
  }

  List<TaskItem> parseTaskRows(Object? rawTasks, {bool planning = false}) {
    if (rawTasks is! List<dynamic>) {
      throw const BackupValidationException('备份缺少合法的 tasks 数组。');
    }

    final Map<String, TaskItem> byId = <String, TaskItem>{};
    final List<TaskItem> parsed = <TaskItem>[];

    for (int index = 0; index < rawTasks.length; index++) {
      final Object? entry = rawTasks[index];
      if (entry is! Map<String, dynamic>) {
        throw BackupValidationException('tasks[$index] 不是合法的对象结构。');
      }
      final TaskItem item = _parseSingleTask(entry, index, planning);
      if (byId.containsKey(item.id)) {
        throw BackupValidationException('备份包含重复的任务 ID：${item.id}');
      }
      byId[item.id] = item;
      parsed.add(item);
    }

    for (final TaskItem item in parsed) {
      final String? parentId = item.parentId;
      if (parentId == null) {
        continue;
      }
      if (parentId == item.id) {
        throw BackupValidationException('任务 ${item.id} 不能将自身设为父节点。');
      }
      final TaskItem? parent = byId[parentId];
      if (parent == null) {
        throw BackupValidationException('任务 ${item.id} 引用了不存在的父节点：$parentId');
      }
      if (!parent.granularity.canBeParentOf(item.granularity)) {
        throw BackupValidationException(
          '任务 ${item.id}（${item.granularity.label}）与父节点 $parentId'
          '（${parent.granularity.label}）违反严格粒度偏序约束。',
        );
      }
      if (!item.isDeleted && parent.isDeleted) {
        throw BackupValidationException(
          '存活任务 ${item.id} 不得指向已软删除的父节点：$parentId',
        );
      }
    }

    parsed.sort(_compareForRestoreInsert);
    return List<TaskItem>.unmodifiable(parsed);
  }

  Map<String, dynamic> _taskToJson(TaskItem task, bool planning) {
    return <String, dynamic>{
      'id': task.id,
      'title': task.title,
      'note': task.note,
      if (task.color case final TaskColor color) 'color_key': color.key,
      'parent_id': task.parentId,
      if (planning) 'goal_id': task.goalId,
      if (planning) 'plan_revision_id': task.planRevisionId,
      if (planning) 'archived_at': task.archivedAtUtcMs,
      'granularity': task.granularity.dbValue,
      'period_key': task.periodKey,
      'original_period_key': task.originalPeriodKey,
      'defer_count': task.deferCount,
      'start_minute': task.startMinute,
      'end_minute': task.endMinute,
      'remind_offset_minutes': task.remindOffsetMinutes,
      'status': task.status.dbValue,
      'sort_order': task.sortOrder,
      'created_at': task.createdAtUtcMs,
      'updated_at': task.updatedAtUtcMs,
      'completed_at': task.completedAtUtcMs,
      'deleted_at': task.deletedAtUtcMs,
    };
  }

  TaskItem _parseSingleTask(
    Map<String, dynamic> map,
    int index,
    bool planning,
  ) {
    final String id = _requireNonEmptyString(map, 'id', index);
    final String rawTitle = _requireNonEmptyString(map, 'title', index);
    final String? note = _optionalString(map, 'note', index);
    final String? colorKey = _optionalString(map, 'color_key', index);
    final TaskColor? color = TaskColor.tryParse(colorKey);
    if (colorKey != null && color == null) {
      throw BackupValidationException('tasks[$index].color_key 不是支持的任务色标。');
    }
    final String? parentId = _optionalString(map, 'parent_id', index);
    final goalId = _optionalString(map, 'goal_id', index);
    final revision = _optionalString(map, 'plan_revision_id', index);
    final archive = _optionalInt(map, 'archived_at', index);
    if (!planning && (goalId != null || revision != null || archive != null)) {
      throw BackupValidationException('tasks[$index] 包含旧版不支持的关联。');
    }
    if (goalId != null && (goalId.trim().isEmpty || parentId != null)) {
      throw BackupValidationException('tasks[$index] 的长期目标无效或重复指定了上级。');
    }
    if (parentId != null && parentId.trim().isEmpty) {
      throw BackupValidationException('tasks[$index].parent_id 不能为空白字符串。');
    }

    final int granValue = _requireInt(map, 'granularity', index);
    final Granularity? granularity = Granularity.tryFromDbValue(granValue);
    if (granularity == null) {
      throw BackupValidationException(
        'tasks[$index].granularity 非法：$granValue',
      );
    }

    final String periodKey = _requireNonEmptyString(map, 'period_key', index);
    final String originalPeriodKey = _requireNonEmptyString(
      map,
      'original_period_key',
      index,
    );
    if (!granularity.isValidPeriodKey(periodKey)) {
      throw BackupValidationException(
        'tasks[$index].period_key "$periodKey" 与粒度 ${granularity.label} 不匹配。',
      );
    }
    if (!granularity.isValidPeriodKey(originalPeriodKey)) {
      throw BackupValidationException(
        'tasks[$index].original_period_key "$originalPeriodKey" '
        '与粒度 ${granularity.label} 不匹配。',
      );
    }

    final int deferCount = _requireInt(map, 'defer_count', index);
    if (deferCount < 0) {
      throw BackupValidationException('tasks[$index].defer_count 不能为负数。');
    }

    final int? startMinute = _optionalInt(map, 'start_minute', index);
    final int? endMinute = _optionalInt(map, 'end_minute', index);
    final int? remindOffsetMinutes = _optionalInt(
      map,
      'remind_offset_minutes',
      index,
    );
    final String? scheduleError = MinuteUtils.validateSchedule(
      isDayTask: granularity == Granularity.day,
      startMinute: startMinute,
      endMinute: endMinute,
      remindOffsetMinutes: remindOffsetMinutes,
    );
    if (scheduleError != null) {
      throw BackupValidationException('tasks[$index] 排期非法：$scheduleError');
    }

    final int statusValue = _requireInt(map, 'status', index);
    final TaskStatus? status = TaskStatus.tryFromDbValue(statusValue);
    if (status == null) {
      throw BackupValidationException('tasks[$index].status 非法：$statusValue');
    }

    final double sortOrder = _requireDouble(map, 'sort_order', index);
    final int createdAt = _requireInt(map, 'created_at', index);
    final int updatedAt = _requireInt(map, 'updated_at', index);
    final int? completedAt = _optionalInt(map, 'completed_at', index);
    final int? deletedAt = _optionalInt(map, 'deleted_at', index);

    if (status == TaskStatus.done && completedAt == null) {
      throw BackupValidationException(
        'tasks[$index] 状态为 DONE 但缺少 completed_at。',
      );
    }
    if (status != TaskStatus.done && completedAt != null) {
      throw BackupValidationException(
        'tasks[$index] 非 DONE 状态不得包含 completed_at。',
      );
    }

    return TaskItem(
      id: id,
      title: rawTitle.trim(),
      note: note,
      color: color,
      parentId: parentId,
      goalId: goalId,
      planRevisionId: revision,
      archivedAtUtcMs: archive,
      granularity: granularity,
      periodKey: periodKey,
      originalPeriodKey: originalPeriodKey,
      deferCount: deferCount,
      startMinute: startMinute,
      endMinute: endMinute,
      remindOffsetMinutes: remindOffsetMinutes,
      notifiedAtUtcMs: null,
      status: status,
      sortOrder: sortOrder,
      createdAtUtcMs: createdAt,
      updatedAtUtcMs: updatedAt,
      completedAtUtcMs: completedAt,
      deletedAtUtcMs: deletedAt,
    );
  }

  static String _requireNonEmptyString(
    Map<String, dynamic> map,
    String key,
    int index,
  ) {
    final Object? value = map[key];
    if (value is! String || value.trim().isEmpty) {
      throw BackupValidationException('tasks[$index].$key 必须为非空字符串。');
    }
    return value;
  }

  static String? _optionalString(
    Map<String, dynamic> map,
    String key,
    int index,
  ) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw BackupValidationException('tasks[$index].$key 必须为字符串或 null。');
    }
    return value;
  }

  static int _requireInt(Map<String, dynamic> map, String key, int index) {
    final Object? value = map[key];
    if (value is! int) {
      throw BackupValidationException('tasks[$index].$key 必须为整数。');
    }
    return value;
  }

  static int? _optionalInt(Map<String, dynamic> map, String key, int index) {
    final Object? value = map[key];
    if (value == null) {
      return null;
    }
    if (value is! int) {
      throw BackupValidationException('tasks[$index].$key 必须为整数或 null。');
    }
    return value;
  }

  static double _requireDouble(
    Map<String, dynamic> map,
    String key,
    int index,
  ) {
    final Object? value = map[key];
    if (value is num && value.isFinite) {
      return value.toDouble();
    }
    throw BackupValidationException('tasks[$index].$key 必须为有限数值。');
  }

  static int _compareForRestoreInsert(TaskItem a, TaskItem b) {
    final int granCmp = b.granularity.dbValue.compareTo(a.granularity.dbValue);
    if (granCmp != 0) {
      return granCmp;
    }
    final int createdCmp = a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
    if (createdCmp != 0) {
      return createdCmp;
    }
    return a.id.compareTo(b.id);
  }
}
