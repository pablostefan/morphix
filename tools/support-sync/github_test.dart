import 'github.dart';

Future<void> main() async {
  await _fetchesAllPagesAndBuildsCanonicalUrls();
  await _rejectsInvalidRepository();
  await _rejectsMalformedResponse();
  print('github_test.dart: all checks passed');
}

Future<void> _fetchesAllPagesAndBuildsCanonicalUrls() async {
  final requested = <Uri>[];
  final request = (Uri uri, {Map<String, Object?>? body}) async {
    requested.add(uri);
    if (uri.queryParameters['page'] == '1') {
      return <Object?>[
        for (var number = 1; number <= 99; number++) _issue(number),
        <String, Object?>{
          'number': 100,
          'title': 'Pull request',
          'labels': <Object?>[],
          'pull_request': <String, Object?>{},
        },
      ];
    }
    return <Object?>[
      <String, Object?>{
        'number': 101,
        'title': 'Second page issue',
        'labels': <Object?>[
          <String, Object?>{'name': 'support'},
        ],
      },
    ];
  };

  final items = await githubIssues(request, 'acme/widgets', 'support intake');
  _expect(requested.length == 2, 'should request both pages');
  _expect(requested.every((uri) => uri.scheme == 'https'), 'should use HTTPS');
  _expect(
    requested.every((uri) => uri.host == 'api.github.com'),
    'should use GitHub API',
  );
  _expect(
    requested[0].queryParameters['state'] == 'all',
    'should include all states',
  );
  _expect(
    requested[0].queryParameters['labels'] == 'support intake',
    'should encode the label',
  );
  _expect(
    requested[0].queryParameters['per_page'] == '100',
    'should request 100 items',
  );
  _expect(
    requested[0].queryParameters['page'] == '1',
    'first page should be page one',
  );
  _expect(
    requested[1].queryParameters['page'] == '2',
    'second page should be page two',
  );
  _expect(items.length == 100, 'should exclude pull requests');
  _expect(
    items.first.url == 'https://github.com/acme/widgets/issues/1',
    'should build a canonical issue URL',
  );
  _expect(items.last.number == 101, 'should append issues from later pages');
  _expect(items.last.tags.single == 'support', 'should read label names');
}

Future<void> _rejectsInvalidRepository() async {
  var called = false;
  final request = (Uri uri, {Map<String, Object?>? body}) async {
    called = true;
    return <Object?>[];
  };

  for (final repo in ['acme/widgets/issues', 'acme/.', 'acme/..']) {
    await _expectFormatException(() => githubIssues(request, repo, 'support'));
  }
  _expect(!called, 'should validate the repository before making a request');
}

Future<void> _rejectsMalformedResponse() async {
  final request = (Uri uri, {Map<String, Object?>? body}) async =>
      <String, Object?>{'unexpected': 'object'};
  await _expectFormatException(
    () => githubIssues(request, 'acme/widgets', 'support'),
  );
}

Map<String, Object?> _issue(int number) => <String, Object?>{
  'number': number,
  'title': 'Issue $number',
  'labels': <Object?>[
    <String, Object?>{'name': 'support'},
  ],
};

Future<void> _expectFormatException(Future<Object?> Function() action) async {
  try {
    await action();
  } on FormatException {
    return;
  }
  throw StateError('Expected FormatException.');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}
