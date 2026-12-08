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
