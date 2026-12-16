import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/domain_exception.dart';
import '../../domain/repositories/sync_backend.dart';
import '../../domain/services/planning_sync_rules.dart';
import '../local/app_database.dart';
import '../local/planning_scope.dart';
import '../sync/sync_record.dart';
import 'planning_journal.dart';

/// Capture the first OLD and last NEW per entity. Some paths update the
/// business row before its revision, some after (including parent deletion).
/// The outermost repository transaction is the indivisible wire operation.
Future<T> planningWrite<T>(AppDatabase db, Future<T> Function() action) =>
    db.transaction(() async {
      if (!await isPlanningAccount(db) ||
          await db
                  .customSelect(
                    "SELECT 1 FROM sync_meta WHERE key='planning_operation'",
                  )
                  .getSingleOrNull() !=
              null) {
        return action();
      }
      final operation = const Uuid().v7();
      await db.customStatement(
        "INSERT INTO sync_meta VALUES('planning_operation',?)",
        [operation],
      );
      final start =
          (await db
                  .customSelect(
                    'SELECT coalesce(max(revision),0) AS n FROM sync_outbox',
                  )
                  .getSingle())
              .read<int>('n');
      final result = await action();
      await _seal(db, operation, start);
      await db.customStatement(
        "DELETE FROM sync_meta WHERE key='planning_operation'",
      );
      return result;
    });

Future<void> _seal(AppDatabase db, String operation, int start) async {
  const rules = PlanningSyncRules();
  final changes = <(String, String), List<SyncOutboxRow>>{};
  final rows =
      await (db.select(db.syncOutbox)
            ..where(
              (t) =>
                  t.revision.isBiggerThanValue(start) &
                  t.entityType.isIn(['task', 'goal']),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.revision)]))
          .get();
  for (final row in rows) {
    changes.putIfAbsent((row.entityType, row.entityId), () => []).add(row);
  }
  // Reject oversized atomic operations here, before an unsendable batch can
  // block the account's outbox. Reserve space for the envelope and clocks.
  const tooLarge = DomainValidationException('本次操作超过同步上限，请分批处理。整批未修改。');
  if (changes.length > PlanningSyncRules.maxEntities) throw tooLarge;
  var bytes = 1024;
  for (final group in changes.values) {
    final first = group.first;
    final before = decodeObject(first.payload)['before'] as SyncJson?;
    final after = asObject(decodeObject(group.last.payload)['after']);
    final goal = first.entityType == 'goal';
    final fields = rules.fields(before, after, goal: goal);
    final eventId = after['plan_revision_id'] as String?;
    SyncJson? event;
    if (!goal && eventId != null && before?['plan_revision_id'] != eventId) {
      final row =
          await (db.select(db.planEvents)..where(
                (e) => e.id.equals(eventId) & e.taskId.equals(first.entityId),
              ))
              .getSingle();
      event = PlanningJournal.json(row);
    }
    if (!goal &&
        event == null &&
        (before == null || fields.any((f) => f != 'sort_order'))) {
      throw StateError('任务与计划记录不完整，已回滚本次操作。');
    }
    final mutation = jsonEncode({
      ...after,
      'event': ?event,
      'base_version': 9223372036854775807,
    });
    bytes += utf8.encode(mutation).length + 1;
    if (bytes > PlanningSyncRules.maxRequestBytes) {
      if (changes.length == 1) {
        throw const DomainValidationException('单项内容超过同步上限，请缩短标题或备注后重试。');
      }
      throw tooLarge;
    }
    final payload = <String, Object?>{
      'operation': operation,
      'before': before,
      'after': after,
      'event': ?event,
    };
    await (db.update(
      db.syncOutbox,
    )..where((t) => t.revision.equals(first.revision))).write(
      SyncOutboxCompanion(
        payload: Value(jsonEncode(payload)),
        fields: Value(jsonEncode(fields)),
        updatedAt: Value(group.last.updatedAt),
      ),
    );
    if (group.length > 1) {
      await (db.delete(db.syncOutbox)..where(
            (t) => t.revision.isIn(group.skip(1).map((r) => r.revision)),
          ))
          .go();
    }
  }
}
