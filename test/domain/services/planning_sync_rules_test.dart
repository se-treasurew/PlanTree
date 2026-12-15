import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/services/planning_sync_rules.dart';

void main() {
  const rules = PlanningSyncRules();
  const before = <String, Object?>{
    'id': 'a',
    'created_at': 1,
    'updated_at': 10,
    'title': '稿件',
    'period_key': '2026-12-14',
    'defer_count': 0,
    'plan_revision_id': 'r1',
    'goal_id': 'g',
    'sort_order': 1.0,
  };
  final moved = {
    ...before,
    'period_key': '2026-12-16',
    'defer_count': 1,
    'plan_revision_id': 'r2',
    'updated_at': 11,
  };
  SyncJson? merge(SyncJson after, SyncJson current, {bool undo = false}) =>
      rules.rebase(
        before: before,
        after: after,
        current: current,
        goal: false,
        fields: rules.fields(before, after, goal: false),
        undo: undo,
      );
  test('different fields keep the remote title and local arrangement', () {
    final result = merge(moved, {...before, 'title': '论文', 'updated_at': 500})!;
    expect(result['title'], '论文');
    expect(result['defer_count'], 1);
    expect(result['updated_at'], 501);
    expect(result['plan_revision_id'], 'r2');
    expect(
      merge({...before, 'note': '新备注'}, moved)!['period_key'],
      '2026-12-16',
    );
  });
  test('day and time are one arrangement even with a faster local clock', () {
    expect(
      merge(
        {...moved, 'updated_at': 900},
        {...before, 'start_minute': 300, 'end_minute': 360},
      ),
      isNull,
    );
    expect(merge(moved, {...before, 'period_key': '2026-12-15'}), isNull);
    expect(
      merge({...before, 'start_minute': 15, 'end_minute': 30}, moved),
      isNull,
    );
  });
  test('goal and parent form one attachment and deletions take priority', () {
    final child = {...before, 'parent_id': 't', 'goal_id': null};
    expect(merge(child, {...before, 'goal_id': 'g2'}), isNull);
    expect(merge(moved, {...before, 'deleted_at': 12}), isNull);
    expect(merge({...before, 'deleted_at': 13}, moved)!['defer_count'], 1);
    expect(merge({...before, 'note': 'a'}, moved, undo: true), isNull);
    expect(merge({...before, 'sort_order': 2.0}, moved), isNull);
  });
}
