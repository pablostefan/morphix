import 'tracker.dart';

const _pageSize = 100;

/// Fetches all issues for [repository] that carry [label].
///
/// Pull requests are excluded because GitHub's issues endpoint also returns
/// pull requests. The request callback owns authentication and transport.
Future<List<TrackerItem>> githubIssues(
  TrackerRequest request,
  String repository,
  String label,
) async {
  final repositoryMatch = RegExp(
    r'^([A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?)/([A-Za-z0-9._-]+)$',
  ).firstMatch(repository);
  if (repositoryMatch == null ||
      const {'.', '..'}.contains(repositoryMatch[2])) {
    throw const FormatException('Invalid GitHub repository');
  }
  if (label.trim().isEmpty) {
    throw const FormatException('GitHub issue label must not be empty.');
  }

  final items = <TrackerItem>[];
  for (var page = 1; ; page++) {
    final uri = Uri.https(
      'api.github.com',
      '/repos/$repository/issues',
      <String, String>{
        'state': 'all',
        'labels': label,
        'per_page': '$_pageSize',
        'page': '$page',
      },
    );
    final response = await request(uri);
    if (response is! List) {
      throw const FormatException('GitHub issues response must be a list.');
    }

    for (final value in response) {
      if (value is! Map) {
        throw const FormatException('GitHub issue must be an object.');
      }
      if (value.containsKey('pull_request')) continue;

      final number = value['number'];
      final title = value['title'];
      final labels = value['labels'];
      if (number is! int || number < 1 || title is! String || labels is! List) {
        throw const FormatException('GitHub issue has invalid fields.');
      }

      final tags = <String>[];
      for (final issueLabel in labels) {
        if (issueLabel is! Map || issueLabel['name'] is! String) {
          throw const FormatException('GitHub issue label has invalid fields.');
        }
        tags.add(issueLabel['name'] as String);
      }

      items.add(
        TrackerItem(
          number: number,
          title: title,
          tags: tags,
          url: 'https://github.com/$repository/issues/$number',
        ),
      );
    }

    if (response.length < _pageSize) return items;
  }
}
