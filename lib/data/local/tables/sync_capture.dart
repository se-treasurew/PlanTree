import 'package:drift/drift.dart';

import '../../../domain/models/app_settings.dart';
import 'planning_capture.dart';

const String _captureEnabled = '''
EXISTS (SELECT 1 FROM sync_meta WHERE key = 'account_id')
AND NOT EXISTS (SELECT 1 FROM sync_meta WHERE key = 'applying_remote')
''';

// These field groups match `server/internal/sync/task_merge.go`. Auditing
// timestamps travel in snapshots, while notification delivery is device-local.
const Map<String, List<String>> _taskGroups = <String, List<String>>{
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
const List<String> _taskIdentity = <String>[
  'id',
  'granularity',
  'original_period_key',
  'created_at',
  'updated_at',
];

const Map<String, String> _preferenceGroups = <String, String>{
  AppSettings.keyDayViewEnabled: 'views',
  AppSettings.keyWeekViewEnabled: 'views',
  AppSettings.keyMonthViewEnabled: 'views',
  AppSettings.keyYearViewEnabled: 'views',
  AppSettings.keyDayTimelineEnabled: AppSettings.keyDayTimelineEnabled,
  AppSettings.keyTimelineDragLockThresholdPercent:
      AppSettings.keyTimelineDragLockThresholdPercent,
};

Future<void> dropSyncCapture(GeneratedDatabase database) async {
  for (final name in const [
    'sync_tasks_insert',
    'sync_tasks_update',
    'sync_long_term_goals_insert',
    'sync_long_term_goals_update',
    'sync_preferences_insert',
    'sync_preferences_update',
  ]) {
    await database.customStatement('DROP TRIGGER IF EXISTS $name');
  }
}

Future<void> installSyncCapture(GeneratedDatabase database) async {
  await dropSyncCapture(database);
  final String taskSnapshot = _taskSnapshot();
  final Map<String, String> changedGroups = <String, String>{
    for (final MapEntry<String, List<String>> group in _taskGroups.entries)
      group.key: group.value
          .map((String column) => 'NEW.$column IS NOT OLD.$column')
          .join(' OR '),
  };
  final String changedFields =
      '''
  (SELECT json_group_array(field) FROM (
    ${changedGroups.entries.map((MapEntry<String, String> group) => "SELECT '${group.key}' AS field WHERE ${group.value}").join('\n    UNION ALL ')}
  ))
  ''';

  await database.customStatement('''
    CREATE TRIGGER sync_tasks_insert AFTER INSERT ON tasks
    WHEN $_captureEnabled
    BEGIN
      INSERT INTO sync_outbox
        (entity_type, entity_id, base_version, payload, fields, updated_at)
      VALUES ('task', NEW.id, 0, $taskSnapshot, '[]', NEW.updated_at);
      UPDATE tasks SET sync_dirty = 1 WHERE id = NEW.id AND sync_dirty = 0;
    END
  ''');
  await database.customStatement('''
    CREATE TRIGGER sync_tasks_update AFTER UPDATE ON tasks
    WHEN $_captureEnabled AND (${changedGroups.values.join(' OR ')})
    BEGIN
      INSERT INTO sync_outbox
        (entity_type, entity_id, base_version, payload, fields, updated_at)
      VALUES (
        'task', NEW.id, OLD.server_version, $taskSnapshot, $changedFields,
        NEW.updated_at
      );
      UPDATE tasks SET sync_dirty = 1 WHERE id = NEW.id AND sync_dirty = 0;
    END
  ''');
  // The repository uses INSERT OR REPLACE. Capture before insertion to compare
  // against the current effective setting, including its implicit default.
  await _installPreferenceCapture(
    database,
    event: 'BEFORE INSERT',
    triggerName: 'sync_preferences_insert',
    previousValue: _preferenceValue('NEW.key', includeIncoming: false),
  );
  await _installPreferenceCapture(
    database,
    event: 'AFTER UPDATE',
    triggerName: 'sync_preferences_update',
    previousValue: 'OLD.value',
  );
  if (await database
          .customSelect(
            "SELECT 1 FROM sync_meta WHERE key='planning_protocol' AND value='2'",
          )
          .getSingleOrNull() !=
      null) {
    await installPlanningCapture(database);
  }
}

String _taskSnapshot() {
  final List<String> columns = <String>[
    ..._taskIdentity,
    for (final List<String> columns in _taskGroups.values) ...columns,
  ];
  return "json_object(${columns.map((String name) => "'$name', NEW.$name").join(', ')})";
}

Future<void> _installPreferenceCapture(
  GeneratedDatabase database, {
  required String event,
  required String triggerName,
  required String previousValue,
}) async {
  final String keys = _preferenceGroups.keys
      .map((String key) => "'$key'")
      .join(', ');
  final String groupName =
      '''
    CASE NEW.key
      ${_preferenceGroups.entries.map((MapEntry<String, String> group) => "WHEN '${group.key}' THEN '${group.value}'").join('\n      ')}
    END
  ''';
  final String snapshot = _preferenceSnapshot();

  await database.customStatement('''
    CREATE TRIGGER $triggerName $event ON app_settings
    WHEN $_captureEnabled AND NEW.key IN ($keys)
      AND NEW.value IS NOT ($previousValue)
    BEGIN
      INSERT INTO sync_outbox
        (entity_type, entity_id, base_version, payload, fields, updated_at)
      VALUES (
        'preferences',
        'preferences',
        COALESCE(CAST((SELECT value FROM sync_meta WHERE key = 'prefs_version') AS INTEGER), 0),
        $snapshot,
        json_array($groupName),
        CAST(unixepoch('subsec') * 1000 AS INTEGER)
      );
    END
  ''');
}

String _preferenceSnapshot() {
  final List<String> fields = <String>[];
  for (final String key in _preferenceGroups.keys) {
    final String value = _preferenceValue("'$key'", includeIncoming: true);
    if (key == AppSettings.keyTimelineDragLockThresholdPercent) {
      const int min = AppSettings.minTimelineDragLockThresholdPercent;
      const int max = AppSettings.maxTimelineDragLockThresholdPercent;
      fields.add("'$key', min($max, max($min, $value))");
    } else {
      fields.add(
        "'$key', json(CASE WHEN $value = 1 THEN 'true' ELSE 'false' END)",
      );
    }
  }
  return 'json_object(${fields.join(', ')})';
}

String _preferenceValue(String key, {required bool includeIncoming}) {
  const String threshold = AppSettings.keyTimelineDragLockThresholdPercent;
  const int defaultThreshold =
      AppSettings.defaultTimelineDragLockThresholdPercent;
  final String storedValue =
      '''
    COALESCE(
      (SELECT value FROM app_settings WHERE key = $key),
      CASE WHEN $key = '$threshold' THEN $defaultThreshold ELSE 1 END
    )
  ''';
  return includeIncoming
      ? 'CASE WHEN NEW.key = $key THEN NEW.value ELSE $storedValue END'
      : storedValue;
}
