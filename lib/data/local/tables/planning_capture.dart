import 'package:drift/drift.dart';

/// Installed only after the local database and authenticated account have
/// opted in. V2 preferences keep their own independent, versioned triggers.
/// OLD is retained until the plan operation is merged or put into a draft.
Future<void> installPlanningCapture(GeneratedDatabase db) async {
  const common = [
    'id',
    'title',
    'note',
    'color_key',
    'sort_order',
    'status',
    'created_at',
    'updated_at',
    'completed_at',
    'archived_at',
    'deleted_at',
  ];
  const task = [
    ...common,
    'parent_id',
    'goal_id',
    'granularity',
    'period_key',
    'original_period_key',
    'defer_count',
    'start_minute',
    'end_minute',
    'remind_offset_minutes',
    'plan_revision_id',
  ];
  for (final table in ['tasks', 'long_term_goals']) {
    final isTask = table == 'tasks';
    final type = isTask ? 'task' : 'goal';
    final columns = isTask ? task : common;
    String snapshot(String row) =>
        "json_object(${columns.map((c) => "'$c', $row.$c").join(',')})";
    for (final event in ['insert', 'update']) {
      final name = 'sync_${table}_$event';
      await db.customStatement('DROP TRIGGER IF EXISTS $name');
      final before = event == 'insert' ? 'NULL' : snapshot('OLD');
      final changed = event == 'insert'
          ? '1'
          : columns.map((c) => 'NEW.$c IS NOT OLD.$c').join(' OR ');
      await db.customStatement('''
        CREATE TRIGGER $name AFTER $event ON $table
        WHEN NOT EXISTS(SELECT 1 FROM sync_meta WHERE key='applying_remote')
          AND ($changed)
        BEGIN
          SELECT CASE WHEN NOT EXISTS(SELECT 1 FROM sync_meta WHERE key='planning_operation')
            THEN RAISE(ABORT,'unscoped planning change') END;
          INSERT INTO sync_outbox(entity_type,entity_id,base_version,payload,fields,updated_at)
          VALUES ('$type',NEW.id,0,json_object('before',$before,'after',${snapshot('NEW')}),'[]',NEW.updated_at);
          ${isTask ? 'UPDATE tasks SET sync_dirty=1 WHERE id=NEW.id AND sync_dirty=0;' : ''}
        END
      ''');
    }
  }
}
