/// Identifies one occurrence on a canvas. A task may have several occurrences.
abstract interface class LayoutTreeNode<T> {
  String get nodeId;
  List<T> get children;
}
