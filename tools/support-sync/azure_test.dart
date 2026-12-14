import 'azure.dart';

Future<void> main() async {
  await _fetchesExactTaggedItemsInBatches();
  await _escapesWiqlValuesAndEncodesPathSegments();
  await _rejectsUnsafeInputs();
  await _acceptsHyphensAndUnderscoresInLabels();
  await _rejectsDuplicateWiqlIds();
  await _rejectsIncompleteBatchResponses();
  print('azure_test.dart: all checks passed');
}

Future<void> _fetchesExactTaggedItemsInBatches() async {
  final batchSizes = <int>[];
  final requestedUris = <Uri>[];
  final requestedBodies = <Map<String, Object?>?>[];

  Future<Object?> fakeRequest(Uri uri, {Map<String, Object?>? body}) async {
    requestedUris.add(uri);
    requestedBodies.add(body);
    if (uri.path.endsWith('/_apis/wit/wiql')) {
      return <String, Object?>{
        'workItems': List<Object?>.generate(
          201,
          (index) => <String, Object?>{'id': index + 1},
        ),
      };
    }

    final ids = body!['ids']! as List<int>;
    batchSizes.add(ids.length);
    return <String, Object?>{
      'value': ids
          .map<Object?>(
            (id) => <String, Object?>{
              'id': id,
              'fields': <String, Object?>{
                'System.Title': 'Issue $id',
                'System.Tags': id == 1 ? 'triaged; support' : 'Supportive',
              },
            },
          )
          .toList(),
    };
  }

  final items = await azureIssues(fakeRequest, 'acme', 'web', 'Support');
  _expect(batchSizes.join(',') == '200,1', 'batches are capped at 200');
  _expect(items.length == 1, 'tag matching is exact');
  _expect(items.single.number == 1, 'item id is preserved');
  _expect(items.single.tags.join(',') == 'triaged,support', 'tags are parsed');
  _expect(
    items.single.url == 'https://dev.azure.com/acme/web/_workitems/edit/1',
    'canonical work item URL is built',
  );
  _expect(
    requestedUris.every((uri) => uri.scheme == 'https'),
    'all requests use HTTPS',
  );
  _expect(
    requestedUris.every((uri) => uri.queryParameters['api-version'] == '7.1'),
    'API version is included',
  );
  _expect(
    (requestedBodies.first!['query'] as String).contains(
      '[System.TeamProject] = @project',
    ),
    'WIQL is scoped to @project',
  );
  _expect(
    (requestedBodies[1]!['fields'] as List<String>).join(',') ==
        'System.Title,System.Tags',
    'batch requests only title and tags',
  );
}

Future<void> _escapesWiqlValuesAndEncodesPathSegments() async {
  String? query;
  Uri? wiqlUri;
  Future<Object?> fakeRequest(Uri uri, {Map<String, Object?>? body}) async {
    wiqlUri = uri;
    query = body!['query'] as String;
    return <String, Object?>{'workItems': <Object?>[]};
  }

  await azureIssues(fakeRequest, 'a cme', 'Web App', "owner's queue");
  _expect(
    wiqlUri!.path == '/a%20cme/Web%20App/_apis/wit/wiql',
    'path segments are URL encoded',
  );
  _expect(
    query!.contains("CONTAINS 'owner''s queue'"),
    'WIQL string literal is escaped',
  );
}

Future<void> _rejectsUnsafeInputs() async {
  Future<Object?> unusedRequest(Uri uri, {Map<String, Object?>? body}) async =>
      throw StateError('request must not run for invalid inputs');

  await _expectThrows<ArgumentError>(
    () => azureIssues(unusedRequest, 'acme/path', 'web', 'support'),
  );
  await _expectThrows<ArgumentError>(
    () => azureIssues(unusedRequest, 'acme', 'web', 'support\nOR 1=1'),
  );
}

Future<void> _acceptsHyphensAndUnderscoresInLabels() async {
  Future<Object?> fakeRequest(Uri uri, {Map<String, Object?>? body}) async =>
      <String, Object?>{'workItems': <Object?>[]};

  final items = await azureIssues(
    fakeRequest,
    'acme',
    'web',
    'support_intake-v2',
  );
  _expect(items.isEmpty, 'hyphens and underscores are valid tag characters');
}

Future<void> _rejectsDuplicateWiqlIds() async {
  Future<Object?> fakeRequest(Uri uri, {Map<String, Object?>? body}) async =>
      <String, Object?>{
        'workItems': <Object?>[
          <String, Object?>{'id': 1},
          <String, Object?>{'id': 1},
        ],
      };

  await _expectThrows<FormatException>(
    () => azureIssues(fakeRequest, 'acme', 'web', 'support'),
  );
}

Future<void> _rejectsIncompleteBatchResponses() async {
  Future<Object?> fakeRequest(Uri uri, {Map<String, Object?>? body}) async {
    if (uri.path.endsWith('/wiql')) {
      return <String, Object?>{
        'workItems': <Object?>[
          <String, Object?>{'id': 1},
          <String, Object?>{'id': 2},
        ],
      };
    }
    return <String, Object?>{
      'value': <Object?>[
        <String, Object?>{
          'id': 1,
          'fields': <String, Object?>{
            'System.Title': 'Issue 1',
            'System.Tags': 'support',
          },
        },
      ],
    };
  }

  await _expectThrows<FormatException>(
    () => azureIssues(fakeRequest, 'acme', 'web', 'support'),
  );
}

Future<void> _expectThrows<T extends Object>(
  Future<Object?> Function() run,
) async {
  try {
    await run();
  } catch (error) {
    if (error is T) return;
    rethrow;
  }
  throw StateError('Expected $T');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError('Check failed: $message');
}
