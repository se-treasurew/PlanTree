import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/domain_exception.dart';
import '../../domain/models/planning_draft.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/planning_repository.dart';
import '../../domain/repositories/sync_backend.dart';
import '../../domain/services/task_lifecycle_service.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import '../sync/sync_record.dart';
import 'local_planning_repository.dart';
import 'local_task_repository.dart';
import 'planning_journal.dart';
import 'planning_transaction.dart';

part 'planning_draft_write.dart';

/// An approval is bound to the versions actually reviewed. One batch is
/// reapplied as one new operation, or rolled back along with its resolution.
final class PlanningDrafts {
  PlanningDrafts(this.db) : tasks = LocalTaskRepository(db);
  final AppDatabase db;
  final LocalTaskRepository tasks;

  Future<List<PlanningDraft>> list() => db.transaction(() async {
    final rows =
        await (db.select(db.syncConflicts)
              ..where(
                (r) =>
                    r.fieldName.isIn([
                      'plan_legacy',
                      'plan_conflict',
                      'plan_rejected',
                    ]) &
                    r.resolvedAt.isNull(),
              )
              ..orderBy([
                (r) => OrderingTerm.asc(r.createdAt),
                (r) => OrderingTerm.asc(r.id),
              ]))
            .get();
    return [for (final row in rows) await _read(row)];
  });

  List<SyncJson> _changes(SyncConflictRow row) =>
      readObjects(decodeObject(row.localValue!)['changes']);

  Future<PlanningDraft> _read(SyncConflictRow row) async {
    var available = true;
    final versions = <Object?>[];
    final items = <PlanningDraftItem>[];
    for (final item in _changes(row)) {
      final goal = item['type'] == 'goal';
      final preferences = item['type'] == preferencesEntity;
      final id = item['id'] as String? ?? '';
      final target = asObject(item['after']);
      final fields = (item['fields']! as List<Object?>).cast<String>();
      final current = preferences
          ? null
          : await db
                .customSelect(
                  'SELECT * FROM ${goal ? 'long_term_goals' : 'tasks'} WHERE id=?',
                  variables: [Variable.withString(id)],
                )
                .getSingleOrNull();
      final data = current?.data;
      final removed = data?['deleted_at'] != null;
      final missing =
          data == null && (item['before'] != null || fields.isNotEmpty);
      final settings = preferences ? await _currentPreferences() : null;
      final parentName = fields.contains('parent_id')
          ? await _parentTitle(target)
          : null;
      final currentName = fields.contains('parent_id') && data != null
          ? await _parentTitle(data)
          : null;
      if (settings != null) versions.add(settings);
      if (fields.contains('parent_id')) versions.add([currentName, parentName]);
      if (!preferences && (removed || missing)) available = false;
      versions.add([
        id,
        data?['updated_at'],
        data?['plan_revision_id'],
        data?['deleted_at'],
      ]);
      final deleting = target['deleted_at'] != null;
      if (deleting) {
        final children = await db
            .customSelect(
              'SELECT id,plan_revision_id,updated_at FROM tasks WHERE ${goal ? 'goal_id' : 'parent_id'}=? AND deleted_at IS NULL ORDER BY id',
              variables: [Variable.withString(id)],
            )
            .get();
        versions.add(children.map((r) => r.data).toList());
      }
      items.add(
        PlanningDraftItem(
          title: preferences ? '日历偏好' : target['title']! as String,
          current: preferences
              ? _describePreferences(settings!, fields)
              : removed
              ? '已删除'
              : data == null
              ? '当前库中没有此项'
              : _summary(data, fields, currentName),
          proposed: preferences
              ? _describePreferences(target, fields)
              : deleting
              ? '删除并解除直属下级的挂载'
              : _summary(target, fields, parentName),
          deletes: deleting,
        ),
      );
    }
    return PlanningDraft(
      id: row.id,
      reason: row.fieldName,
      items: items,
      version: jsonEncode(versions),
      canApply: available,
    );
  }

  Future<String?> _parentTitle(SyncJson row) async {
    final task = row['parent_id'];
    final id = task ?? row['goal_id'];
    if (id == null) return null;
    final parent = await db
        .customSelect(
          "SELECT title, deleted_at FROM ${task == null ? 'long_term_goals' : 'tasks'} WHERE id=?",
          variables: [Variable.withString(id as String)],
        )
        .getSingleOrNull();
    if (parent == null || parent.data['deleted_at'] != null) return '原上级已不可用';
    return "${task == null ? '长期目标' : '上级任务'}「${parent.read<String>('title')}」";
  }

  Future<SyncJson> _currentPreferences() async {
    final prefs = {...defaultSyncedPreferences};
    for (final row in await db.select(db.appSettingsEntries).get()) {
      if (!prefs.containsKey(row.key)) continue;
      prefs[row.key] = prefs[row.key] is bool ? row.value == 1 : row.value;
    }
    return prefs;
  }

  String _describePreferences(SyncJson prefs, List<String> fields) {
    final show = fields.isEmpty ? preferenceFieldGroups.keys : fields;
    final visible = [
      for (final pair in preferenceFieldGroups['views']!.indexed)
        if (prefs[pair.$2] == true) const ['日', '周', '月', '年'][pair.$1],
    ].join('、');
    return [
      if (show.contains('views')) '日历视图 $visible',
      if (show.contains('day_timeline_enabled'))
        "时间轴${prefs['day_timeline_enabled'] == true ? '开启' : '关闭'}",
      if (show.contains('timeline_drag_lock_threshold_percent'))
        "拖动锁定阈值 ${prefs['timeline_drag_lock_threshold_percent']}%",
    ].join(' · ');
  }

  String _summary(SyncJson r, List<String> fields, String? parent) {
    final day = r['period_key'];
    String time(int minute) =>
        "${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}";
    final start = r['start_minute'] as int?;
    return [
      if (day != null) '$day',
      if (start != null) '${time(start)}–${time(r['end_minute']! as int)}',
      if (fields.contains('title')) r['title']! as String,
      if (fields.contains('note')) r['note'] as String? ?? '无备注',
      if (fields.contains('color_key')) r['color_key'] as String? ?? '无色标',
      if (fields.contains('parent_id')) parent ?? '独立任务',
      if (fields.contains('schedule') && start == null) '无排期',
      if (fields.contains('schedule') && r['remind_offset_minutes'] != null)
        '提前 ${r['remind_offset_minutes']} 分钟',
      if (fields.contains('sort_order') && !fields.contains('period'))
        '顺序 ${r['sort_order']}',
      if (r['archived_at'] != null) '已归档',
      switch (r['status']) {
        1 => '已完成',
        2 => '已取消',
        _ => '待办',
      },
    ].join(' · ');
  }

  Future<void> resolve(
    PlanningDraft draft, {
    required bool apply,
    List<ScheduleOverlapApproval> approvals = const [],
  }) => planningWrite(db, () async {
    if (!await isPlanningAccount(db)) {
      throw const DomainValidationException('请先核对账号。');
    }
    final row =
        await (db.select(db.syncConflicts)
              ..where((c) => c.id.equals(draft.id) & c.resolvedAt.isNull()))
            .getSingleOrNull();
    if (row == null) return;
    final latest = await _read(row);
    if (latest.version != draft.version) {
      throw const DomainValidationException('当前安排已变化，请重新查看草稿。');
    }
    if (apply) {
      if (!latest.canApply) {
        throw const DomainValidationException('任务已删除或缺失，不能覆盖。');
      }
      await _apply(_changes(row), approvals);
    }
    await (db.update(
      db.syncConflicts,
    )..where((c) => c.id.equals(row.id))).write(
      SyncConflictsCompanion(
        resolvedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  });
}
