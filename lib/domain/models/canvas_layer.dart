/// Visibility is local to a drawing. History also controls the existing
/// month subscription, so a hidden history layer never needs to be loaded.
enum CanvasLayer {
  independent,
  completed,
  cancelled,
  history,
  links,
  crossPeriod,
  historyLinks,
  colors,
  notes,
  guides;

  bool get hidesTasks =>
      this == independent || this == completed || this == cancelled;
}
