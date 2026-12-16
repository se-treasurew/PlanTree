import '../models/planning_draft.dart';
import '../models/schedule_overlap.dart';

enum PlanningTransition { upgrade, join, review, restore, current }

/// A decision is valid only for the inspected server, account and cursors.
typedef PlanningReview = ({
  String accountId,
  Uri server,
  PlanningTransition transition,
  String epoch,
  int latest,
  String? localEpoch,
  int sequence,
  int pending,
  bool inFlight,
});

/// Deliberately separate from the legacy login contract. No handshake runs
/// as a side effect of opening settings, fetching status or signing in.
abstract interface class PlanningAccountController {
  Future<bool> hasOfflinePlanningContent();
  Future<PlanningReview> inspectPlanning();
  Future<void> confirmPlanning(
    PlanningReview review, {
    required bool backupConfirmed,
    required bool devicesSynced,
  });
  Future<List<PlanningDraft>> planningDrafts();
  Future<void> resolvePlanningDraft(
    PlanningDraft draft, {
    required bool apply,
    required List<ScheduleOverlapApproval> approvals,
  });
}
