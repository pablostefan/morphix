import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_command.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_feedback.dart';
import 'package:morphix/src/ci/ci_targets.dart';

/// Serves [responses] by request path prefix and records the request URLs.
Future<(HttpServer, List<Uri>)> _serve(Map<String, Object> responses) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final seen = <Uri>[];
  server.listen((req) async {
    seen.add(req.uri);
    final key = responses.keys.firstWhere(
      (k) => req.uri.path.contains(k),
      orElse: () => '',
    );
    req.response
      ..statusCode = key.isEmpty ? 404 : 200
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(responses[key] ?? <Object>[]));
    await req.response.close();
  });
  return (server, seen);
}

/// Serves one `(status, body)` per value of the `page` query parameter
/// (500 with an empty body when the page has no entry).
Future<HttpServer> _servePages(Map<int, (int, Object)> pages) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final page = int.tryParse(req.uri.queryParameters['page'] ?? '') ?? 1;
    final (status, body) = pages[page] ?? (500, <Object>[]);
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await req.response.close();
  });
  return server;
}

CiContext _ctx(
  CiProvider provider,
  String api, {
  String project = '7',
  String branch = 'main',
}) =>
    CiContext(
      provider: provider,
      event: CiEvent.push,
      branch: branch,
      sha: 'abc123',
      token: 'secret',
      apiUrl: api,
      projectId: project,
      repoSlug: 'acme/ds',
    );

void main() {
  group('openPullRequestBranches', () {
    for (final provider in [
      CiProvider.github,
      CiProvider.gitlab,
      CiProvider.azure
    ]) {
      final validItem = switch (provider) {
        CiProvider.github => {
            'head': {'ref': 'feature-x'}
          },
        CiProvider.gitlab => {'source_branch': 'feature-x'},
        CiProvider.azure => {'sourceRefName': 'refs/heads/feature-x'},
        _ => throw StateError('unexpected provider'),
      };
      Object response(List<Object?> items) =>
          provider == CiProvider.azure ? {'value': items} : items;

      test(
          '$provider rejects invalid payloads and items, but accepts empty lists',
          () async {
        for (final payload in [
          {'message': 'error'},
          provider == CiProvider.azure ? <Object>[] : {'value': <Object>[]},
          response([validItem, <String, Object>{}]),
          response([validItem, null]),
          response([validItem, 42]),
          if (provider == CiProvider.azure) ...[
            {
              'count': 2,
              'value': [validItem]
            },
            response([
              {'sourceRefName': 'refs/tags/v1'}
            ]),
          ],
          response([
            validItem,
            switch (provider) {
              CiProvider.github => {
                  'head': {'ref': ''}
                },
              CiProvider.gitlab => {'source_branch': 5},
              CiProvider.azure => {'sourceRefName': 'refs/heads/'},
              _ => throw StateError('unexpected provider'),
            }
          ]),
        ]) {
          final server = await _servePages({1: (200, payload)});
          try {
            expect(
                await openPullRequestBranches(
                    _ctx(provider, 'http://localhost:${server.port}')),
                isNull,
                reason: '$provider: $payload');
          } finally {
            await server.close(force: true);
          }
        }
        final server = await _servePages({1: (200, response([]))});
        addTearDown(() => server.close(force: true));
        expect(
            await openPullRequestBranches(
                _ctx(provider, 'http://localhost:${server.port}')),
            isEmpty);
      });
    }
    test('GitHub: head refs of open pull requests', () async {
      final (server, seen) = await _serve({
        '/pulls': [
          {
            'head': {'ref': 'feat/a'},
          },
          {
            'head': {'ref': 'fix-b'},
          },
        ],
      });
      addTearDown(() => server.close(force: true));
      final branches = await openPullRequestBranches(
        _ctx(CiProvider.github, 'http://localhost:${server.port}'),
      );
      expect(branches, {'feat/a', 'fix-b'});
      expect(seen.single.queryParameters['state'], 'open');
    });

    test('GitLab: source branches of opened merge requests', () async {
      final (server, seen) = await _serve({
        '/merge_requests': [
          {'source_branch': 'feature-x'},
          {'source_branch': 'hotfix'},
        ],
      });
      addTearDown(() => server.close(force: true));
      final branches = await openPullRequestBranches(
        _ctx(CiProvider.gitlab, 'http://localhost:${server.port}'),
      );
      expect(branches, {'feature-x', 'hotfix'});
      expect(seen.single.queryParameters['state'], 'opened');
    });

    test('Azure DevOps: strips refs/heads from active pull requests', () async {
      final (server, seen) = await _serve({
        '/pullrequests': {
          'value': [
            {'sourceRefName': 'refs/heads/feature/login'},
            {'sourceRefName': 'refs/heads/main-fix'},
          ],
        },
      });
      addTearDown(() => server.close(force: true));
      final branches = await openPullRequestBranches(
        _ctx(CiProvider.azure, 'http://localhost:${server.port}'),
      );
      expect(branches, {'feature/login', 'main-fix'});
      expect(seen.single.queryParameters['searchCriteria.status'], 'active');
    });

    test('GitHub: null when the API answers 500', () async {
      final server = await _servePages({1: (500, <Object>[])});
      addTearDown(() => server.close(force: true));
      expect(
        await openPullRequestBranches(
          _ctx(CiProvider.github, 'http://localhost:${server.port}'),
        ),
        isNull,
      );
    });

    test('GitHub: null, not a partial set, when page 2 fails', () async {
      final server = await _servePages({
        1: (
          200,
          [
            for (var i = 0; i < 100; i++)
              {
                'head': {'ref': 'branch-$i'},
              },
          ],
        ),
        2: (500, <Object>[]),
      });
      addTearDown(() => server.close(force: true));
      expect(
        await openPullRequestBranches(
          _ctx(CiProvider.github, 'http://localhost:${server.port}'),
        ),
        isNull,
      );
    });

    test('GitHub: null when every page is full up to the cap', () async {
      final full = (
        200,
        [
          for (var i = 0; i < 100; i++)
            {
              'head': {'ref': 'branch-$i'},
            },
        ],
      );
      final server = await _servePages({
        for (var page = 1; page <= 20; page++) page: full,
      });
      addTearDown(() => server.close(force: true));
      expect(
        await openPullRequestBranches(
          _ctx(CiProvider.github, 'http://localhost:${server.port}'),
        ),
        isNull,
      );
    });

    test('is null without a token or on a local run', () async {
      expect(
        await openPullRequestBranches(
          const CiContext(
            provider: CiProvider.gitlab,
            event: CiEvent.push,
            branch: 'main',
            sha: 'a',
            apiUrl: 'http://localhost:1',
          ),
        ),
        isNull,
      );
      expect(
        await openPullRequestBranches(_ctx(CiProvider.local, 'http://x')),
        isNull,
      );
    });
  });

  group('prune', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('morphix_prune_test_');
      File('${root.path}/morphix.yaml').writeAsStringSync(
        'default_branch: main\npreviews:\n  target: artifact\n',
      );
      for (final slug in ['main', 'feature-x', 'old-branch']) {
        Directory(
          '${root.path}/.morphix/site/$slug',
        ).createSync(recursive: true);
        File(
          '${root.path}/.morphix/site/$slug/index.html',
        ).writeAsStringSync('');
      }
    });

    tearDown(() => root.deleteSync(recursive: true));

    Future<CiRunner> runner(HttpServer server) async {
      final config = MorphixCiConfig.load('${root.path}/morphix.yaml');
      return CiRunner(
        config: config,
        ctx: _ctx(CiProvider.gitlab, 'http://localhost:${server.port}'),
        workDir: '${root.path}/.morphix/work',
      );
    }

    test('removes previews without an open PR, keeps main', () async {
      final (server, _) = await _serve({
        '/merge_requests': [
          {'source_branch': 'feature-x'},
        ],
      });
      addTearDown(() => server.close(force: true));

      expect(await (await runner(server)).prune(), 0);

      final left = Directory('${root.path}/.morphix/site')
          .listSync()
          .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
          .toSet();
      expect(left, {'main', 'feature-x'});
    });

    test('keeps the preview of the branch of this run', () async {
      final (server, _) = await _serve({'/merge_requests': <Object>[]});
      addTearDown(() => server.close(force: true));
      final config = MorphixCiConfig.load('${root.path}/morphix.yaml');
      final run = CiRunner(
        config: config,
        ctx: _ctx(
          CiProvider.gitlab,
          'http://localhost:${server.port}',
          branch: 'old-branch',
        ),
        workDir: '${root.path}/.morphix/work',
      );

      expect(await run.prune(), 0);
      expect(slugifiedKept(root), {'main', 'old-branch'});
    });

    test('API failure returns 1 and removes nothing', () async {
      final server = await _servePages({1: (500, <Object>[])});
      addTearDown(() => server.close(force: true));
      final config = MorphixCiConfig.load('${root.path}/morphix.yaml');
      final run = CiRunner(
        config: config,
        ctx: _ctx(CiProvider.github, 'http://localhost:${server.port}'),
        workDir: '${root.path}/.morphix/work',
      );

      expect(await run.prune(), 1);
      expect(slugifiedKept(root), {'main', 'feature-x', 'old-branch'});
    });

    test('invalid API response preserves all artifacts', () async {
      final (server, _) = await _serve({
        '/merge_requests': [
          {'source_branch': 'feature-x'},
          <String, Object>{},
        ],
      });
      addTearDown(() => server.close(force: true));
      expect(await (await runner(server)).prune(), 1);
      expect(slugifiedKept(root), {'main', 'feature-x', 'old-branch'});
    });

    test('--dry-run only lists', () async {
      final (server, _) = await _serve({'/merge_requests': <Object>[]});
      addTearDown(() => server.close(force: true));

      expect(await (await runner(server)).prune(dryRun: true), 0);
      expect(
        Directory('${root.path}/.morphix/site/old-branch').existsSync(),
        isTrue,
      );
    });

    test('slugifies branch names before comparing', () async {
      final (server, _) = await _serve({
        '/merge_requests': [
          {'source_branch': 'Feature/X'},
        ],
      });
      addTearDown(() => server.close(force: true));
      await (await runner(server)).prune();
      expect(slugifiedKept(root), contains('feature-x'));
    });

    test('reports removed files and bytes for local artifacts', () async {
      File('${root.path}/.morphix/site/old-branch/index.html')
          .writeAsStringSync('1234');
      final target = ArtifactTarget(
        config: MorphixCiConfig.load('${root.path}/morphix.yaml'),
        siteDir: '${root.path}/.morphix/site',
      );

      final stats = await target.removeAll(['old-branch']);

      expect(stats.previewCount, 1);
      expect(stats.fileCount, 1);
      expect(stats.bytes, 4);
      expect(stats.bytesKnown, isTrue);
    });
  });
}

Set<String> slugifiedKept(Directory root) =>
    Directory('${root.path}/.morphix/site')
        .listSync()
        .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
        .toSet();
