import '../../domain/models/domain_exception.dart';
import 'app_database.dart';

/// P2 cannot produce data for the V2 sync endpoint, even after a database
/// was reopened or an account was disconnected with unsent work.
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
        "SELECT 1 FROM sync_meta WHERE key='planning_local' "
        'UNION ALL SELECT 1 FROM long_term_goals '
        'UNION ALL SELECT 1 FROM plan_events LIMIT 1',
      )
      .getSingleOrNull();
  return rows != null;
}

Future<void> markLocalPlanning(AppDatabase db) => db.customStatement(
  "INSERT OR IGNORE INTO sync_meta (key, value) VALUES ('planning_local', '1')",
);
