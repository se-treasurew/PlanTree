import '../../domain/models/domain_exception.dart';
import 'app_database.dart';

Future<bool> isPlanningAccount(AppDatabase db) async =>
    await db
        .customSelect(
          "SELECT 1 FROM sync_meta WHERE key='planning_protocol' AND value='2' "
          "AND EXISTS(SELECT 1 FROM sync_meta WHERE key='account_id')",
        )
        .getSingleOrNull() !=
    null;

/// Reopening an opted-in account must not reinitialize the V2 triggers.
Future<bool> reopenPlanningAccount(AppDatabase db, String userId) async {
  if (!await isPlanningAccount(db)) return false;
  final owner = await (db.select(
    db.syncMeta,
  )..where((row) => row.key.equals('account_id'))).getSingle();
  if (owner.value != userId || userId.isEmpty) {
    throw const DomainValidationException('本机规划库与登录账号不一致。');
  }
  return true;
}

Future<bool> hasPlanningContent(AppDatabase db) async =>
    await db
        .customSelect(
          'SELECT 1 FROM long_term_goals UNION ALL SELECT 1 FROM plan_events '
          'UNION ALL SELECT 1 FROM tasks WHERE goal_id IS NOT NULL OR '
          'archived_at IS NOT NULL OR plan_revision_id IS NOT NULL LIMIT 1',
        )
        .getSingleOrNull() !=
    null;

Future<void> requirePlanningScope(AppDatabase db) async {
  if (!await isPlanningAccount(db)) await requireOfflinePlanning(db);
}

/// Offline imports cannot be used to bypass account protocol negotiation.
Future<void> requireOfflinePlanning(AppDatabase db) async {
  final online = await db
      .customSelect(
        "SELECT 1 FROM sync_meta WHERE key IN ('account_id','inflight_batch','sync_epoch') "
        'UNION ALL SELECT 1 FROM sync_outbox LIMIT 1',
      )
      .getSingleOrNull();
  if (online != null) {
    throw const DomainValidationException('请在独立本地库中操作，不能使用同步账号库。');
  }
}

Future<bool> hasPlanningData(AppDatabase db) async {
  final rows = await db
      .customSelect(
        "SELECT 1 FROM sync_meta WHERE key IN ('planning_local','planning_protocol') "
        'UNION ALL SELECT 1 FROM long_term_goals '
        'UNION ALL SELECT 1 FROM plan_events LIMIT 1',
      )
      .getSingleOrNull();
  return rows != null;
}

Future<void> markLocalPlanning(AppDatabase db) => db.customStatement(
  "INSERT OR IGNORE INTO sync_meta (key, value) VALUES ('planning_local', '1')",
);
