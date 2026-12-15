import '../../../domain/models/plan_batch.dart';
import '../../../domain/services/planning_branch_service.dart';

extension PlanActionText on PlanAction {
  String get verb => switch (this) {
    PlanAction.complete => '完成',
    PlanAction.cancel => '取消任务',
    PlanAction.reopen => '恢复待办',
    PlanAction.archive => '归档',
    PlanAction.unarchive => '取消归档',
    PlanAction.defer => '顺延',
    PlanAction.reschedule => '改期',
  };
}

String branchSummary(
  PlanAction action,
  Map<String, ChildDecision> decisions,
  BranchImpact impact,
  BranchPreview preview,
) {
  final counts = <ChildAction, int>{};
  for (final d in decisions.values) {
    counts[d.action] = (counts[d.action] ?? 0) + 1;
  }
  final following = preview.followsParent.length;
  final preserved = impact.pending.length - decisions.length - following;
  return [
    if (decisions.isEmpty) action.changesPeriod ? '下级时间保持不变' : '保留全部下级待办和提醒',
    if (counts[ChildAction.complete] case final n?) '完成 $n 项',
    if (counts[ChildAction.cancel] case final n?) '取消 $n 项',
    if (counts[ChildAction.move] case final n?) '移出 $n 个分支',
    if (counts[ChildAction.reschedule] case final n?) '改期 $n 项',
    if (following > 0) '随上级移出 $following 项',
    if (decisions.isNotEmpty && preserved > 0) '保留 $preserved 项',
    if (preview.crossPeriod.isNotEmpty) '跨期 ${preview.crossPeriod.length} 项',
  ].join(' · ');
}
