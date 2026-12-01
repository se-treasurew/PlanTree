import 'task_item.dart';
import 'task_status.dart';

/// Enriched legal parent task candidate annotated with period-overlap status
/// and chronological distance relative to a specific child task.
class ParentCandidateEntry {
  const ParentCandidateEntry({
    required this.task,
    required this.isMatchingPeriod,
    required this.periodDistanceDays,
  });

  final TaskItem task;
  final bool isMatchingPeriod;
  final int periodDistanceDays;

  /// True when the candidate's calendar period does not overlap the child's
  /// calendar period (still a legal attribution target under strict partial order).
  bool get isCrossPeriod => !isMatchingPeriod;

  /// True when the candidate is already `DONE` or `CANCELLED`.
  bool get isFinished => task.status != TaskStatus.todo;

  /// True when this candidate belongs in the default focused recommendation list
  /// (overlapping period and currently active `TODO`).
  bool get isRecommended => isMatchingPeriod && !isFinished;
}

/// Partitioned catalog of legal live parent candidates for a child task.
class ParentCandidateCatalog {
  const ParentCandidateCatalog({
    required this.recommended,
    required this.otherCandidates,
    required this.currentSelection,
  });

  /// Active (`TODO`) coarser-granularity tasks whose period overlaps the child.
  final List<ParentCandidateEntry> recommended;

  /// Cross-period or finished (`DONE`/`CANCELLED`) legal parents, ordered by
  /// active-first and chronological proximity.
  final List<ParentCandidateEntry> otherCandidates;

  /// Entry for the task's currently attached legal parent, if any, regardless
  /// of whether it is in [recommended] or [otherCandidates] or filtered by search.
  final ParentCandidateEntry? currentSelection;

  /// All filtered candidates across both sections in display order.
  List<ParentCandidateEntry> get all =>
      <ParentCandidateEntry>[...recommended, ...otherCandidates];
}
