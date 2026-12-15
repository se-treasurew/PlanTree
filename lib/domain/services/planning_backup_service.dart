import '../../core/utils/minute_utils.dart';
import '../models/domain_exception.dart';
import '../models/granularity.dart';
import '../models/long_term_goal.dart';
import '../models/plan_event.dart';
import '../models/task_color.dart';
import '../models/task_item.dart';
import '../models/task_status.dart';
import 'backup_validator_service.dart';
import 'plan_history_service.dart';

typedef _Json = Map<String, dynamic>;

class PlanningBackup {
  PlanningBackup({
    required Iterable<TaskItem> tasks,
    Iterable<LongTermGoal> goals = const [],
    Iterable<PlanEvent> events = const [],
  }) : tasks = List.unmodifiable(tasks),
       goals = List.unmodifiable(goals),
       events = List.unmodifiable(events);

  final List<TaskItem> tasks;
  final List<LongTermGoal> goals;
  final List<PlanEvent> events;
}

/// Format 2. Task-only v1 data takes the exact same validation path as V2.
class PlanningBackupService {
  const PlanningBackupService();
  static const _tasks = BackupValidatorService();

  Map<String, dynamic> serialize(PlanningBackup data) => {
    'format_version': 2,
    'tasks': _tasks.serializeTasks(data.tasks, planning: true),
    'goals': data.goals
        .map(
          (g) => <String, dynamic>{
            'id': g.id,
            'title': g.title,
            'note': g.note,
            'color_key': g.color?.key,
            'sort_order': g.sortOrder,
            'status': g.isDone ? 1 : 0,
            'created_at': g.createdAtUtcMs,
            'updated_at': g.updatedAtUtcMs,
            'completed_at': g.completedAtUtcMs,
            'archived_at': g.archivedAtUtcMs,
            'deleted_at': g.deletedAtUtcMs,
          },
        )
        .toList(),
    'plan_events': data.events.map(_eventJson).toList(),
  };

  PlanningBackup parse(Map<String, dynamic> payload) {
    final version = payload['format_version'];
    if (version == 1) {
      return PlanningBackup(tasks: _tasks.parseAndValidateForRestore(payload));
    }
    if (version is! int || version != 2) {
      throw const BackupValidationException('请选择版本 1 或 2 的 PlanTree 备份。');
    }
    final tasks = _tasks.parseTaskRows(payload['tasks'], planning: true);
    final goals = <String, LongTermGoal>{};
    for (final row in _rows(payload, 'goals')) {
      final goal = _parseGoal(row);
      if (goals.containsKey(goal.id)) _invalid('长期目标 ID 重复');
      goals[goal.id] = goal;
    }
    final byId = {for (final t in tasks) t.id: t};
    for (final task in tasks) {
      if (task.goalId == null) continue;
      final goal = goals[task.goalId];
      if (goal == null || (!task.isDeleted && goal.isDeleted)) {
        _invalid('任务引用了不存在或已删除的长期目标');
      }
    }
    final events = <String, PlanEvent>{};
    final operations = <(String, String)>{};
    final periods = PlanPeriodIndex();
    for (final row in _rows(payload, 'plan_events')) {
      final task = byId[_text(row, 'task_id')];
      if (task == null) _invalid('历史缺少对应任务');
      final event = parseEvent(row, task, periods: periods);
      if (event.operationId case final operation?) {
        if (!operations.add((operation, task.id))) _invalid('同一次操作不能重复写入同一任务');
      }
      if (events.containsKey(event.id)) _invalid('计划修订 ID 重复');
      events[event.id] = event;
    }

    // Walk backward from each actual head. Removing visited revisions catches
    // cycles, disconnected chains and sharing. Restore predecessors first.
    final ordered = <PlanEvent>[];
    for (final task in tasks) {
      var cursor = task.planRevisionId;
      var period = task.periodKey;
      var schedule = scheduleOf(task);
      var status = task.status;
      var archive = task.archivedAtUtcMs;
      var title = task.title;
      final chain = <PlanEvent>[];
      while (cursor != null) {
        final event = events.remove(cursor);
        if (event == null ||
            event.taskId != task.id ||
            event.toPeriod != period ||
            event.afterStatus != status ||
            event.afterArchivedAt != archive ||
            event.afterSchedule != schedule) {
          _invalid('计划修订与任务或前后记录不一致');
        }
        // P2 did not capture content edits. Validate the title only across
        // revisions that explicitly carry P3 operation identity.
        if (event.operationId != null) {
          if ((event.afterTitle ?? event.title) != title ||
              (event.action == 'delete' &&
                  (!task.isDeleted || chain.isNotEmpty))) {
            _invalid('任务与计划事件中的标题或删除记录不一致');
          }
          _checkAction(event);
        }
        title = event.title;
        chain.add(event);
        cursor = event.previousId;
        period = event.fromPeriod;
        status = event.beforeStatus;
        archive = event.beforeArchivedAt;
        schedule = event.beforeSchedule;
      }
      if (archive != null) _invalid('任务归档缺少对应操作');
      if (chain.isNotEmpty &&
          chain.last.operationId != null &&
          const {'create', 'copy'}.contains(chain.last.action)) {
        var count = 0;
        PlanEvent? prior;
        for (final event in chain.reversed) {
          if (event.action == 'defer') count++;
          if (event.action == 'undo' && prior?.action == 'defer') count--;
          prior = event;
        }
        if (chain.last.fromPeriod != task.originalPeriodKey ||
            count != task.deferCount) {
          _invalid('完整历史与原始周期或顺延次数不一致');
        }
      }
      ordered.addAll(chain.reversed);
    }
    if (events.isNotEmpty) _invalid('包含未关联到当前任务的历史');
    return PlanningBackup(tasks: tasks, goals: goals.values, events: ordered);
  }

  void _checkAction(PlanEvent e) {
    final moved = e.fromPeriod != e.toPeriod;
    final status = e.beforeStatus != e.afterStatus;
    final archive = e.beforeArchivedAt != e.afterArchivedAt;
    final valid = switch (e.action) {
      'create' || 'copy' =>
        e.previousId == null &&
            !moved &&
            !status &&
            !archive &&
            e.beforeStatus == TaskStatus.todo &&
            e.beforeSchedule == e.afterSchedule,
      'defer' || 'reschedule' => moved && !status && !archive,
      'schedule' =>
        !moved && !status && !archive && e.beforeSchedule != e.afterSchedule,
      'complete' || 'catch_up' =>
        !moved && !archive && status && e.afterStatus == TaskStatus.done,
      'cancel' =>
        !moved && !archive && status && e.afterStatus == TaskStatus.cancelled,
      'reopen' =>
        !moved && !archive && status && e.afterStatus == TaskStatus.todo,
      'archive' => !moved && !status && archive && e.beforeArchivedAt == null,
      'unarchive' => !moved && !status && archive && e.afterArchivedAt == null,
      'edit' || 'delete' || 'reparent' =>
        !moved && !status && !archive && e.beforeSchedule == e.afterSchedule,
      'undo' => e.previousId != null,
      _ => false,
    };
    if (!valid) _invalid('计划动作与状态变化不一致');
  }

  LongTermGoal _parseGoal(_Json row) {
    final key = _optional<String>(row, 'color_key');
    final color = TaskColor.tryParse(key);
    if (key != null && color == null) _invalid('长期目标色标无效');
    final weight = row['sort_order'];
    if (weight is! num || !weight.isFinite) _invalid('长期目标排序值无效');
    final completed = _optional<int>(row, 'completed_at');
    if (_int(row, 'status') != (completed == null ? 0 : 1)) {
      _invalid('长期目标的状态和完成时间不一致');
    }
    return LongTermGoal(
      _text(row, 'id'),
      _text(row, 'title').trim(),
      note: _optional<String>(row, 'note'),
      color: color,
      sortOrder: weight.toDouble(),
      createdAtUtcMs: _int(row, 'created_at'),
      updatedAtUtcMs: _int(row, 'updated_at'),
      completedAtUtcMs: completed,
      archivedAtUtcMs: _optional<int>(row, 'archived_at'),
      deletedAtUtcMs: _optional<int>(row, 'deleted_at'),
    );
  }

  Map<String, dynamic> scheduleJson(PlanSchedule value) => {
    'start_minute': value.start,
    'end_minute': value.end,
    'remind_offset_minutes': value.remind,
  };

  _Json _eventJson(PlanEvent e) => {
    'id': e.id,
    'task_id': e.taskId,
    'previous_id': e.previousId,
    if (e.operationId != null) 'operation_id': e.operationId,
    if (e.afterTitle != null) 'after_title': e.afterTitle,
    if (e.afterParentPath != null) 'after_parent_path': e.afterParentPath,
    if (e.beforeArchivedAt != null) 'before_archived_at': e.beforeArchivedAt,
    if (e.afterArchivedAt != null) 'after_archived_at': e.afterArchivedAt,
    'action': e.action,
    'occurred_at': e.occurredAtUtcMs,
    'local_day': e.localDay,
    'title': e.title,
    'parent_path': e.parentPath,
    'from_period': e.fromPeriod,
    'to_period': e.toPeriod,
    'before_schedule': scheduleJson(e.beforeSchedule),
    'after_schedule': scheduleJson(e.afterSchedule),
    'before_status': e.beforeStatus.dbValue,
    'after_status': e.afterStatus.dbValue,
  };

  PlanEvent parseEvent(
    Map<String, dynamic> row,
    TaskItem task, {
    required PlanPeriodIndex periods,
  }) {
    List<String> path(String key) {
      final items = row[key];
      if (items is! List<Object?> ||
          items.any((e) => e is! String || e.trim().isEmpty)) {
        _invalid('历史中的目标路径无效');
      }
      return items.cast<String>();
    }

    final day = _text(row, 'local_day');
    final from = _text(row, 'from_period');
    final to = _text(row, 'to_period');
    final action = _text(row, 'action');
    final scale = task.granularity;
    // Period keys of the same scale sort chronologically once validated.
    if (periods.range(Granularity.day, day) == null ||
        periods.range(scale, from) == null ||
        periods.range(scale, to) == null ||
        (action == 'defer' && from.compareTo(to) >= 0)) {
      _invalid('历史中的日期或任务周期无效');
    }
    TaskStatus status(String key) =>
        TaskStatus.tryFromDbValue(_int(row, key)) ?? _invalid('历史状态无效');
    PlanSchedule schedule(String key) {
      final value = row[key];
      if (value is! _Json) _invalid('历史排期格式无效');
      final result = (
        start: _optional<int>(value, 'start_minute'),
        end: _optional<int>(value, 'end_minute'),
        remind: _optional<int>(value, 'remind_offset_minutes'),
      );
      final error = MinuteUtils.validateSchedule(
        isDayTask: scale == Granularity.day,
        startMinute: result.start,
        endMinute: result.end,
        remindOffsetMinutes: result.remind,
      );
      if (error != null) _invalid(error);
      return result;
    }

    return PlanEvent(
      id: _text(row, 'id'),
      taskId: task.id,
      previousId: _optional<String>(row, 'previous_id'),
      action: action,
      occurredAtUtcMs: _int(row, 'occurred_at'),
      localDay: day,
      title: _text(row, 'title'),
      parentPath: path('parent_path'),
      afterParentPath: row['after_parent_path'] == null
          ? null
          : path('after_parent_path'),
      afterTitle: row['after_title'] == null ? null : _text(row, 'after_title'),
      operationId: row['operation_id'] == null
          ? null
          : _text(row, 'operation_id'),
      beforeArchivedAt: _optional<int>(row, 'before_archived_at'),
      afterArchivedAt: _optional<int>(row, 'after_archived_at'),
      fromPeriod: from,
      toPeriod: to,
      beforeSchedule: schedule('before_schedule'),
      afterSchedule: schedule('after_schedule'),
      beforeStatus: status('before_status'),
      afterStatus: status('after_status'),
    );
  }

  Iterable<_Json> _rows(_Json data, String key) sync* {
    final rows = data[key];
    if (rows is! List<Object?>) _invalid('缺少 $key 数组');
    for (final row in rows) {
      if (row is! _Json) _invalid('$key 包含无效数据');
      yield row;
    }
  }

  T? _optional<T>(_Json row, String key) {
    final value = row[key];
    if (value == null || value is T) return value as T?;
    _invalid('$key 字段类型错误');
  }

  int _int(_Json row, String key) =>
      _optional<int>(row, key) ?? _invalid('缺少 $key');

  String _text(_Json row, String key) {
    final text = _optional<String>(row, key);
    if (text == null || text.trim().isEmpty) _invalid('$key 不能为空');
    return text;
  }

  Never _invalid(String reason) =>
      throw BackupValidationException('备份无效，$reason。');
}
