typedef TrackerRequest = Future<Object?> Function(
  Uri uri, {
  Map<String, Object?>? body,
});

class TrackerItem {
  TrackerItem({
    required this.number,
    required this.title,
    required this.tags,
    required this.url,
  });

  final int number;
  final String title;
  final List<String> tags;
  final String url;
}
