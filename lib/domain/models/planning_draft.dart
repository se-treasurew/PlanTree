/// A rejected action is not part of the task's history. It can be reviewed
/// on the originating device, even after restarting the application.
final class PlanningDraft {
  const PlanningDraft({
    required this.id,
    required this.reason,
    required this.items,
    required this.version,
    required this.canApply,
  });
  final String id;
  final String reason;
  final List<PlanningDraftItem> items;
  final String version;
  final bool canApply;
  bool get deletes => items.any((item) => item.deletes);
}

final class PlanningDraftItem {
  const PlanningDraftItem({
    required this.title,
    required this.current,
    required this.proposed,
    required this.deletes,
  });
  final String title;
  final String current;
  final String proposed;
  final bool deletes;
}
