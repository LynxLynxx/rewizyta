/// What a list's local read came to. An empty list is only [ready]: a failed
/// read never shows the text of an empty one.
enum ListStatus() {
  loading,
  failed,
  ready;

  /// A stream error keeps the rows that are already on screen.
  ListStatus get afterError => this == ready ? ready : failed;
}
