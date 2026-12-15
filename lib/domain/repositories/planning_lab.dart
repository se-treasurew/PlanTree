import '../models/planning_draft.dart';
import '../models/planning_snapshot.dart';
import '../models/schedule_overlap.dart';
import 'planning_repository.dart';

enum LabStage { preparing, upgrade, waiting, workspace, restore, review }

/// Only the opt-in, loopback acceptance entry implements this boundary.
/// Production login and the P3 local workspace do not use the lab.
abstract interface class PlanningLab {
  String get label;
  PlanningRepository get repository;
  Stream<int> get localWrites;
  Stream<int> get remoteHints;
  String? get backupPath;
  Future<LabStage> connect({
    bool confirmedRestore = false,
    bool reviewLegacy = false,
  });
  Future<void> enable();
  Future<bool> get hasLocalWorkspace;
  Future<PlanningSnapshot> load();
  Future<int> pending();
  Future<List<PlanningDraft>> drafts();
  Future<void> resolve(
    PlanningDraft draft,
    bool apply,
    List<ScheduleOverlapApproval> approvals,
  );
  Future<void> simulateRestore();
  Future<void> close();
}
