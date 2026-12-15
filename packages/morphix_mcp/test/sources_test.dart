import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

const token = 'tok-123-secret';

GitHubApi api(http.Client client) =>
    GitHubApi(client, apiUrl: 'https://api.github.com', token: token);

PreviewStore store(http.Client client) =>
    PreviewStore(client, baseUrl: 'https://acme.github.io/ds');

MockClient status(int code, {String body = ''}) =>
    MockClient((_) async => http.Response(body, code));

Future<String> messageOf(Future<Object?> Function() run) async {
  try {
    await run();
  } on MorphixMcpException catch (e) {
    return e.message;
  }
  fail('expected a MorphixMcpException');
}

void main() {
  group('review requests', () {
    const head = 'abcdef1234567890abcdef1234567890abcdef12';
    const base = '1111111111111111111111111111111111111111';

    String body(Map<String, Object?> payload) =>
        'worker note\n<!-- morphix-review-v1:'
        '${base64Encode(utf8.encode(jsonEncode(payload)))} -->';

    Map<String, Object?> comment(int id, String login, String text) => {
      'id': id,
      'user': {'login': login},
      'body': text,
    };

    test('paginates and accepts only matching trusted requests', () async {
      final firstPage = [
        for (var i = 0; i < 100; i++) comment(i + 1, 'morphix-worker', 'note'),
      ];
      final valid = <String, Object?>{
        'repo': 'Acme/DS',
        'pr': 12,
        'headSha': 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        'baseSha': base,
        'kind': 'request',
        'text': 'Confira o estado de loading.',
        'component': 'ds_button',
        'story': 'loading',
        'side': 'head',
        'theme': 'dark',
        'region': {'x': 0.1, 'y': 0.2, 'width': 0.3, 'height': 0.4},
      };
      final approval = {...valid, 'kind': 'approve'};
      final wrongRepo = {...valid, 'repo': 'other/ds'};
      final wrongPr = {...valid, 'pr': 13};
      final requests = <http.BaseRequest>[];
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/events')) {
          return http.Response('[]', 200);
        }
        requests.add(request);
        final page = int.parse(request.url.queryParameters['page']!);
        return http.Response(
          jsonEncode(
            page == 1
                ? firstPage
                : [
                    comment(201, 'other-worker', body(valid)),
                    comment(202, 'morphix-worker', body(approval)),
                    comment(203, 'morphix-worker', body(wrongRepo)),
                    comment(204, 'morphix-worker', body(wrongPr)),
                    comment(205, 'morphix-worker', body(valid)),
                    comment(206, 'morphix-worker', 'not a marker'),
                  ],
          ),
          200,
        );
      });

      final result = await api(client).reviewRequests(
        'acme/ds',
        12,
        trustedLogin: 'morphix-worker',
        headSha: head,
        baseSha: base,
      );

      expect(requests, hasLength(2));
      expect(requests.last.url.queryParameters['page'], '2');
      expect(
        requests.every((r) => r.url.path.endsWith('/issues/12/comments')),
        isTrue,
      );
      expect(result, hasLength(1));
      expect(result.single.id, 205);
      expect(result.single.stale, isTrue);
      expect(result.single.theme, 'dark');
      expect(result.single.region, {
        'x': 0.1,
        'y': 0.2,
        'width': 0.3,
        'height': 0.4,
      });
    });

    test('drops conversations from before the latest reopening', () async {
      Map<String, Object?> at(int id, String createdAt) => {
        ...comment(
          id,
          'morphix-worker',
          body({
            'repo': 'acme/ds',
            'pr': 12,
            'headSha': head,
            'baseSha': base,
            'kind': 'request',
            'text': 'Pedido $id',
            'component': 'ds_button',
            'story': 'primary',
            'side': 'head',
          }),
        ),
        'created_at': createdAt,
      };
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/events')) {
          return http.Response(
            jsonEncode([
              {'event': 'closed', 'created_at': '2026-12-01T10:00:00Z'},
              {'event': 'reopened', 'created_at': '2026-12-01T11:00:00Z'},
              {'event': 'closed', 'created_at': '2026-12-02T10:00:00Z'},
              {'event': 'reopened', 'created_at': '2026-12-02T11:00:00Z'},
            ]),
            200,
          );
        }
        return http.Response(
          jsonEncode([
            at(1, '2026-12-01T09:00:00Z'),
            at(2, '2026-12-01T12:00:00Z'),
            at(3, '2026-12-02T11:00:00Z'),
            at(4, '2026-12-02T11:00:01Z'),
            comment(
              5,
              'morphix-worker',
              body({
                'repo': 'acme/ds',
                'pr': 12,
                'headSha': head,
                'baseSha': base,
                'kind': 'request',
                'text': 'Sem data',
                'component': 'ds_button',
                'story': 'primary',
                'side': 'head',
              }),
            ),
          ]),
          200,
        );
      });

      final result = await api(client).reviewEvents(
        'acme/ds',
        12,
        trustedLogin: 'morphix-worker',
        headSha: head,
        baseSha: base,
      );

      expect(result.map((r) => r.id), [4]);
    });

    Future<void> expectInvalidHistory(int code, String body) async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(body, code);
      });

      expect(
        await messageOf(
          () => api(client).reviewEvents(
            'acme/ds',
            12,
            trustedLogin: 'morphix-worker',
            headSha: head,
            baseSha: base,
          ),
        ),
        contains('Histórico de eventos'),
      );
      expect(paths, hasLength(1));
      expect(paths.single, endsWith('/issues/12/events'));
    }

    test('rejects an HTTP error from the event history', () async {
      await expectInvalidHistory(404, 'not found');
    });

    test('rejects an object instead of an event list', () async {
      await expectInvalidHistory(200, '{"event":"closed"}');
    });

    test('rejects an event item without the event field', () async {
      await expectInvalidHistory(
        200,
        '[{"created_at":"2026-12-01T10:00:00Z"}]',
      );
    });

    test('fails closed when the reopening history is too long', () async {
      final page = [
        for (var i = 0; i < 100; i++)
          {'event': 'labeled', 'created_at': '2026-12-01T10:00:00Z'},
      ];
      final client = MockClient(
        (request) async => http.Response(
          request.url.path.endsWith('/events') ? jsonEncode(page) : '[]',
          200,
        ),
      );
      expect(
        await messageOf(
          () => api(client).reviewEvents(
            'acme/ds',
            12,
            trustedLogin: 'morphix-worker',
            headSha: head,
            baseSha: base,
          ),
        ),
        contains('reabertura'),
      );
    });

    test('ignores malformed marker and out-of-bounds region', () async {
      final invalidRegion = {
        'repo': 'acme/ds',
        'pr': 12,
        'headSha': head,
        'baseSha': base,
        'kind': 'request',
        'text': 'Check this.',
        'component': 'ds_button',
        'story': 'primary',
        'side': 'base',
        'region': {'x': 0.9, 'y': 0.2, 'width': 0.3, 'height': 0.4},
      };
      final invalidTheme = {...invalidRegion, 'theme': 'sunset'};
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/events')) {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode([
            comment(1, 'morphix-worker', body(invalidRegion)),
            comment(2, 'morphix-worker', '${body(invalidRegion)} trailing'),
            comment(3, 'morphix-worker', body(invalidTheme)),
          ]),
          200,
        );
      });
      expect(
        await api(client).reviewRequests(
          'acme/ds',
          12,
          trustedLogin: 'morphix-worker',
          headSha: head,
          baseSha: base,
        ),
        isEmpty,
      );
    });

    test('accepts point regions and rejects a single zero dimension', () async {
      Map<String, Object?> payload(Map<String, double> region) => {
        'repo': 'acme/ds',
        'pr': 12,
        'headSha': head,
        'baseSha': base,
        'kind': 'request',
        'text': 'Check this point.',
        'component': 'ds_button',
        'story': 'primary',
        'side': 'base',
        'region': region,
      };
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/events')) {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode([
            comment(
              1,
              'morphix-worker',
              body(payload({'x': 1, 'y': 1, 'width': 0, 'height': 0})),
            ),
            comment(
              2,
              'morphix-worker',
              body(payload({'x': 0.2, 'y': 0.3, 'width': 0, 'height': 0.4})),
            ),
            comment(
              3,
              'morphix-worker',
              body(payload({'x': 0.2, 'y': 0.3, 'width': 0.4, 'height': 0})),
            ),
          ]),
          200,
        );
      });

      final result = await api(client).reviewRequests(
        'acme/ds',
        12,
        trustedLogin: 'morphix-worker',
        headSha: head,
        baseSha: base,
      );

      expect(result, hasLength(1));
      expect(result.single.id, 1);
      expect(result.single.region, {
        'x': 1.0,
        'y': 1.0,
        'width': 0.0,
        'height': 0.0,
      });
    });
  });

  group('Authorization', () {
    test('goes only to the GitHub API, never to the preview host', () async {
      final fixture = FixtureHttp();
      await fixture.snapshot(token: token);
      final hosts = fixture.requests.map((r) => r.url.host).toSet();
      expect(hosts, {'api.github.com', 'acme.github.io'});
      for (final r in fixture.requests) {
        if (r.url.host == 'api.github.com') {
          expect(r.headers['Authorization'], 'Bearer $token');
        } else {
          expect(r.headers.containsKey('Authorization'), isFalse);
          expect(r.headers.values.join(), isNot(contains(token)));
        }
      }
    });

    test('is omitted when there is no token', () async {
      final fixture = FixtureHttp();
      await fixture.snapshot(token: '  ');
      expect(
        fixture.requests.any((r) => r.headers.containsKey('Authorization')),
        isFalse,
      );
    });
  });

  group('errors never carry the token', () {
    test('401, 403 and 500 from the API', () async {
      for (final code in [401, 403, 500]) {
        final client = status(code, body: 'echo $token');
        final message = await messageOf(
          () => api(client).pullRequest('a/b', 1),
        );
        expect(message, contains('$code'), reason: '$code');
        expect(message, isNot(contains(token)), reason: '$code');
      }
    });

    test('404 and invalid JSON from the API', () async {
      expect(
        await messageOf(() => api(status(404)).pullRequest('a/b', 1)),
        contains('não encontrada'),
      );
      final message = await messageOf(
        () => api(status(200, body: 'not json $token')).pullRequest('a/b', 1),
      );
      expect(message, isNot(contains(token)));
    });

    test('network exception on the API', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('failed with $token'),
      );
      final message = await messageOf(() => api(client).pullRequest('a/b', 1));
      expect(message, isNot(contains(token)));
      expect(message, contains('ClientException'));
    });

    test('errors from the preview host', () async {
      final failing = MockClient(
        (_) async => throw http.ClientException('failed with $token'),
      );
      final message = await messageOf(() => store(failing).json('main', 'x'));
      expect(message, isNot(contains(token)));
      expect(
        await messageOf(() => store(status(500)).json('main', 'x')),
        contains('500'),
      );
    });
  });

  group('pullFiles pagination', () {
    List<Map<String, String>> page(int n) => [
      for (var i = 0; i < n; i++)
        {'filename': 'f$i.dart', 'status': 'modified'},
    ];

    test('stops at a page with fewer than 100 files', () async {
      final pages = <String?>[];
      final client = MockClient((r) async {
        pages.add(r.url.queryParameters['page']);
        final n = r.url.queryParameters['page'] == '1' ? 100 : 30;
        return http.Response(jsonEncode(page(n)), 200);
      });
      final files = await api(client).pullFiles('a/b', 1);
      expect(files, hasLength(130));
      expect(pages, ['1', '2']);
    });

    test('stops after one short page', () async {
      var calls = 0;
      final client = MockClient((r) async {
        calls++;
        return http.Response(jsonEncode(page(3)), 200);
      });
      expect(await api(client).pullFiles('a/b', 1), hasLength(3));
      expect(calls, 1);
    });

    test('stops at maxFilePages', () async {
      var calls = 0;
      final client = MockClient((r) async {
        calls++;
        return http.Response(jsonEncode(page(100)), 200);
      });
      final files = await api(client).pullFiles('a/b', 1);
      expect(calls, GitHubApi.maxFilePages);
      expect(files, hasLength(GitHubApi.maxFilePages * 100));
    });
  });

  group('reviewCheck', () {
    test('reads the conclusion and title', () async {
      final fixture = FixtureHttp();
      final check = await api(
        fixture.client,
      ).reviewCheck('acme/ds', 'abc', reviewCheckName);
      expect(check?.conclusion, 'neutral');
      expect(check?.title, '2 components changed visually');
    });

    test('is null on error, missing or empty', () async {
      for (final client in [
        status(500),
        status(403),
        status(404),
        status(200, body: '{"check_runs": []}'),
        MockClient((_) async => throw http.ClientException('x')),
      ]) {
        expect(await api(client).reviewCheck('a/b', 'abc', 'n'), isNull);
      }
    });
  });

  group('PreviewStore', () {
    test('builds the URL with the version', () {
      final s = store(status(200));
      expect(
        s.url('main', 'a/b.json'),
        'https://acme.github.io/ds/main/a/b.json',
      );
      expect(
        s.url('main', 'a/b.json', version: 'abc'),
        'https://acme.github.io/ds/main/a/b.json?v=abc',
      );
    });

    test('an image above maxImageBytes is not returned', () async {
      final big = List.filled(PreviewStore.maxImageBytes + 1, 0);
      final exact = List.filled(PreviewStore.maxImageBytes, 0);
      expect(
        await store(
          MockClient((_) async => http.Response.bytes(big, 200)),
        ).bytes('main', 'x.png'),
        isNull,
      );
      expect(
        await store(
          MockClient((_) async => http.Response.bytes(exact, 200)),
        ).bytes('main', 'x.png'),
        hasLength(PreviewStore.maxImageBytes),
      );
    });

    test('404 and 403 are null, invalid or non-object JSON is null', () async {
      expect(await store(status(404)).json('main', 'x'), isNull);
      expect(await store(status(403)).json('main', 'x'), isNull);
      expect(await store(status(200, body: 'nope')).json('main', 'x'), isNull);
      expect(await store(status(200, body: '[1]')).json('main', 'x'), isNull);
      expect(await store(status(200, body: '{"a": 1}')).json('main', 'x'), {
        'a': 1,
      });
    });

    test('without a base URL it asks nothing', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      });
      final s = PreviewStore(client, baseUrl: '');
      expect(s.available, isFalse);
      expect(await s.json('main', 'x'), isNull);
      expect(await s.bytes('main', 'x'), isNull);
      expect(calls, 0);
    });
  });
}
