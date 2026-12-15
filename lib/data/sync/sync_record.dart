import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/task_color.dart';
import '../../domain/repositories/sync_backend.dart';
import '../local/app_database.dart';

const String taskEntity = 'task';
const String preferencesEntity = 'preferences';

const Map<String, List<String>> taskFieldGroups = <String, List<String>>{
  'title': <String>['title'],
  'note': <String>['note'],
  'parent_id': <String>['parent_id'],
  'period': <String>['period_key', 'defer_count'],
  'schedule': <String>['start_minute', 'end_minute', 'remind_offset_minutes'],
  'status': <String>['status', 'completed_at'],
  'sort_order': <String>['sort_order'],
  'deleted_at': <String>['deleted_at'],
  'color_key': <String>['color_key'],
};

const Map<String, List<String>> preferenceFieldGroups = <String, List<String>>{
  'views': <String>[
    AppSettings.keyDayViewEnabled,
    AppSettings.keyWeekViewEnabled,
    AppSettings.keyMonthViewEnabled,
    AppSettings.keyYearViewEnabled,
  ],
  AppSettings.keyDayTimelineEnabled: <String>[
    AppSettings.keyDayTimelineEnabled,
  ],
  AppSettings.keyTimelineDragLockThresholdPercent: <String>[
    AppSettings.keyTimelineDragLockThresholdPercent,
  ],
};

const SyncJson defaultSyncedPreferences = <String, Object?>{
  AppSettings.keyDayViewEnabled: true,
  AppSettings.keyWeekViewEnabled: true,
  AppSettings.keyMonthViewEnabled: true,
  AppSettings.keyYearViewEnabled: true,
  AppSettings.keyDayTimelineEnabled: true,
  AppSettings.keyTimelineDragLockThresholdPercent:
      AppSettings.defaultTimelineDragLockThresholdPercent,
};

SyncJson mergeTask(SyncJson? authoritative, SyncOutboxRow draft) {
  final SyncJson local = decodeObject(draft.payload);
  if (authoritative == null) {
    return local;
  }
  if (authoritative['deleted_at'] != null) {
    return authoritative;
  }
  final Iterable<String> fields = decodeFields(draft.fields);
  final Set<String> groups = (fields.isEmpty ? taskFieldGroups.keys : fields)
      .toSet();
  if (fields.isEmpty && local['color_key'] == null) {
    // An older creation replay did not select the new color field.
    groups.remove('color_key');
  }
  final bool changedPeriod = local['period_key'] != authoritative['period_key'];
  if (changedPeriod) {
    if (groups.contains('period')) {
      groups.add('sort_order');
    } else {
      // This draft carries a weight from the neighbors in the old period.
      groups.remove('sort_order');
    }
  }
  final SyncJson projected = _applyGroups(
    authoritative,
    local,
    taskFieldGroups,
    groups,
  );
  projected['updated_at'] =
      (authoritative['updated_at']! as int) > (local['updated_at']! as int)
      ? authoritative['updated_at']
      : local['updated_at'];
  if ((authoritative['defer_count']! as int) >
      (projected['defer_count']! as int)) {
    projected['defer_count'] = authoritative['defer_count'];
  }
  return projected;
}

SyncJson mergePreferences(SyncJson authoritative, SyncOutboxRow draft) {
  final List<String> fields = decodeFields(draft.fields);
  return _applyGroups(
    authoritative,
    decodeObject(draft.payload),
    preferenceFieldGroups,
    fields.isEmpty ? preferenceFieldGroups.keys : fields,
  );
}

SyncJson _applyGroups(
  SyncJson base,
  SyncJson edit,
  Map<String, List<String>> groups,
  Iterable<String> fields,
) {
  final SyncJson result = <String, Object?>{...base};
  for (final String field in fields) {
    final List<String>? keys = groups[field];
    if (keys == null) {
      throw FormatException('Unknown synchronization field group: $field');
    }
    for (final String key in keys) {
      result[key] = edit[key];
    }
  }
  return result;
}

TasksCompanion toTaskCompanion(
  SyncJson task,
  TaskRow? previous, {
  required bool dirty,
}) {
  final String period = task['period_key']! as String;
  final int? start = task['start_minute'] as int?;
  final int? offset = task['remind_offset_minutes'] as int?;
  final Object? color = task['color_key'];
  if (color != null &&
      (color is! String || TaskColor.tryParse(color) == null)) {
    throw const FormatException('Invalid synchronized task color.');
  }
  final int? notified =
      previous != null &&
          previous.periodKey == period &&
          previous.startMinute == start &&
          previous.remindOffsetMinutes == offset
      ? previous.notifiedAt
      : null;
  return TasksCompanion.insert(
    id: task['id']! as String,
    title: task['title']! as String,
    colorKey: Value<String?>(color as String?),
    note: Value<String?>(task['note'] as String?),
    parentId: Value<String?>(task['parent_id'] as String?),
    goalId: Value(task['goal_id'] as String?),
    planRevisionId: Value(task['plan_revision_id'] as String?),
    archivedAt: Value(task['archived_at'] as int?),
    granularity: task['granularity']! as int,
    periodKey: period,
    originalPeriodKey: task['original_period_key']! as String,
    deferCount: Value<int>(task['defer_count']! as int),
    startMinute: Value<int?>(start),
    endMinute: Value<int?>(task['end_minute'] as int?),
    remindOffsetMinutes: Value<int?>(offset),
    notifiedAt: Value<int?>(notified),
    status: Value<int>(task['status']! as int),
    sortOrder: Value<double>((task['sort_order']! as num).toDouble()),
    createdAt: task['created_at']! as int,
    updatedAt: task['updated_at']! as int,
    completedAt: Value<int?>(task['completed_at'] as int?),
    deletedAt: Value<int?>(task['deleted_at'] as int?),
    serverVersion: Value<int>(task['server_version'] as int? ?? 0),
    syncDirty: Value<int>(dirty ? 1 : 0),
    lastModifiedBy: Value<String?>(task['last_modified_by'] as String?),
  );
}

SyncJson decodeObject(String value) => asObject(jsonDecode(value));

SyncJson asObject(Object? value) {
  if (value case final Map<String, Object?> object) {
    return object;
  }
  throw const FormatException('Expected a synchronization JSON object.');
}

List<SyncJson> readObjects(Object? value) {
  if (value == null) {
    return const <SyncJson>[];
  }
  return (value as List<Object?>).map(asObject).toList(growable: false);
}

List<String> decodeFields(String json) =>
    (jsonDecode(json) as List<Object?>).cast<String>();

bool pushRequiresTaskColors(SyncJson request) =>
    readObjects(request['tasks']).any(
      (SyncJson task) =>
          task.containsKey('color_key') ||
          (task['fields'] as List<Object?>?)?.contains('color_key') == true,
    );
