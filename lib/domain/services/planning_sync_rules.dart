import '../repositories/sync_backend.dart';

/// A local intention is compared with the values the user actually edited.
/// A device timestamp cannot overrule a newer accepted arrangement.
class PlanningSyncRules {
  const PlanningSyncRules();

  static const maxEntities = 4096;
  static const maxRequestBytes = 4 * 1024 * 1024;

  static const _common = <String, List<String>>{
    'title': ['title'],
    'note': ['note'],
    'color_key': ['color_key'],
    'sort_order': ['sort_order'],
    'status': ['status', 'completed_at'],
    'archived_at': ['archived_at'],
    'deleted_at': ['deleted_at'],
  };
  static const _task = <String, List<String>>{
    ..._common,
    'parent_id': ['parent_id', 'goal_id'],
    'period': ['period_key', 'defer_count'],
    'schedule': ['start_minute', 'end_minute', 'remind_offset_minutes'],
  };

  List<String> fields(SyncJson? before, SyncJson after, {required bool goal}) {
    if (before == null) return const [];
    return [
      for (final entry in (goal ? _common : _task).entries)
        if (_different(before, after, entry.value)) entry.key,
    ];
  }

  /// Returns null for an unmergeable intention. The caller keeps the complete
  /// operation as a draft, including the event, outside the confirmed chain.
  SyncJson? rebase({
    required SyncJson? before,
    required SyncJson after,
    required SyncJson? current,
    required bool goal,
    required List<String> fields,
    bool undo = false,
  }) {
    if (before == null) return current == null ? {...after} : null;
    if (current == null ||
        current['deleted_at'] != null ||
        current['id'] != after['id'] ||
        current['created_at'] != before['created_at']) {
      return null;
    }
    if (undo &&
        (before['plan_revision_id'] != current['plan_revision_id'] ||
            before['updated_at'] != current['updated_at'])) {
      return null;
    }
    final groups = goal ? _common : _task;
    final result = {...current};
    final moving = fields.contains('period');
    if (!goal &&
        (moving || fields.contains('schedule')) &&
        _different(before, current, [
          ..._task['period']!,
          ..._task['schedule']!,
        ])) {
      return null;
    }
    for (final name in fields) {
      final keys = groups[name];
      if (keys == null) throw const FormatException('不支持的同步字段。');
      if (name == 'sort_order' &&
          !goal &&
          !moving &&
          before['period_key'] != current['period_key']) {
        return null;
      }
      if (name != 'deleted_at' &&
          !(moving && name == 'sort_order') &&
          _different(before, current, keys)) {
        return null;
      }
      for (final key in keys) {
        result[key] = after[key];
      }
    }
    if (!goal) result['plan_revision_id'] = after['plan_revision_id'];
    if (moving) result['sort_order'] = after['sort_order'];
    final remoteTime = current['updated_at']! as int;
    final edited = after['updated_at']! as int;
    result['updated_at'] = edited > remoteTime ? edited : remoteTime + 1;
    return result;
  }

  bool _different(SyncJson a, SyncJson b, Iterable<String> keys) =>
      keys.any((key) => a[key] != b[key]);
}
