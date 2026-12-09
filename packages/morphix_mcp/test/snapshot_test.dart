import 'dart:convert';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

Map<String, String> pull(void Function(Map<String, Object?> head) edit) {
  final json = fixtureJson('pull.json');
  edit(json['head']! as Map<String, Object?>);
  return {'pull.json': jsonEncode(json)};
}

void main() {
  group('parsePrNumber', () {
    test('accepts number, #number and a link of the same repo', () {
      expect(parsePrNumber('12', 'acme/ds'), 12);
      expect(parsePrNumber(' #12 ', 'acme/ds'), 12);
      expect(
        parsePrNumber('https://github.com/acme/ds/pull/12', 'acme/ds'),
        12,
      );
      expect(
        parsePrNumber('https://github.com/Acme/DS/pull/7/files', 'acme/ds'),
        7,
      );
    });

    test('refuses a link of another repo', () {
      expect(
        () => parsePrNumber('https://github.com/evil/ds/pull/12', 'acme/ds'),
        throwsA(
          isA<MorphixMcpException>().having(
            (e) => e.message,
            'message',
            contains('evil/ds'),
          ),
        ),
      );
    });

    test('refuses garbage', () {
      for (final input in ['', 'abc', '12; rm -rf', 'pull/12', '-1']) {
        expect(
          () => parsePrNumber(input, 'acme/ds'),
          throwsA(isA<MorphixMcpException>()),
          reason: input,
        );
      }
    });
  });

  group('PrLoader cache', () {
    test('serves from cache inside the ttl and reloads after it', () async {
      var now = DateTime.utc(2026, 1, 1);
      final http = FixtureHttp();
      final loader = http.loader(now: () => now);
      int pullRequests() =>
          http.requests.where((r) => r.url.path.endsWith('/pulls/12')).length;

      final first = await loader.load('12');
      expect(pullRequests(), 1);

      now = now.add(const Duration(seconds: 59));
      expect(await loader.load('#12'), same(first));
      expect(pullRequests(), 1);

      now = now.add(const Duration(seconds: 2));
      final third = await loader.load('12');
      expect(third, isNot(same(first)));
      expect(pullRequests(), 2);
    });
  });

  group('PrSnapshot.gaps', () {
    test('a complete preview has none', () async {
      final s = await FixtureHttp().snapshot();
      expect(s.gaps, isEmpty);
      expect(s.slug, fixtureSlug);
      expect(s.version, 'abcdef123456');
      expect(s.check?.conclusion, 'neutral');
    });

    test('fork: head.repo null asks nothing from the preview', () async {
      final http = FixtureHttp(overrides: pull((h) => h['repo'] = null));
      final s = await http.snapshot();
      expect(s.gaps, containsAll([Gap.fork, Gap.noPreview, Gap.noVisual]));
      expect(s.manifest, isNull);
      expect(http.requests.map((r) => r.url.host).toSet(), {'api.github.com'});
    });

    test('fork: another full_name asks nothing from the preview', () async {
      final http = FixtureHttp(
        overrides: pull((h) => h['repo'] = {'full_name': 'someone/ds'}),
      );
      final s = await http.snapshot();
      expect(s.pr.isFork, isTrue);
      expect(s.gaps, contains(Gap.fork));
      expect(http.requests.map((r) => r.url.host).toSet(), {'api.github.com'});
    });

    test('no preview URL', () async {
      final http = FixtureHttp();
      final s = await http.loader(previewsUrl: '').load('12');
      expect(s.gaps, containsAll([Gap.noPreviewsUrl, Gap.noVisual]));
      expect(s.gaps, isNot(contains(Gap.noPreview)));
      expect(http.requests.map((r) => r.url.host).toSet(), {'api.github.com'});
      expect(s.studioUrl(), isEmpty);
    });

    test('nothing published for the branch', () async {
      final s = await FixtureHttp(
        missing: {'morphix_manifest.json', 'morphix-review.json'},
      ).snapshot();
      expect(s.gaps, contains(Gap.noPreview));
      expect(s.gaps, isNot(contains(Gap.noVisual)));
      expect(s.studioUrl(), isEmpty);
    });

    test('no visual: review and report are 404', () async {
      final s = await FixtureHttp(
        missing: {'morphix-review.json', 'report.json'},
      ).snapshot();
      expect(s.gaps, contains(Gap.noVisual));
      expect(s.gaps, isNot(contains(Gap.noPreview)));
      expect(s.hasVisual, isFalse);
    });

    test('no impact', () async {
      final s = await FixtureHttp(
        missing: {'impact.json', 'morphix-review.json'},
      ).snapshot();
      expect(s.gaps, contains(Gap.noImpact));
    });

    test(
      'impact.json missing but enabled in the review is not a gap',
      () async {
        final s = await FixtureHttp(missing: {'impact.json'}).snapshot();
        expect(s.gaps, isNot(contains(Gap.noImpact)));
      },
    );

    test('stale: published sha differs from the PR head', () async {
      final s = await FixtureHttp(
        overrides: pull((h) => h['sha'] = 'ffffffffffffffffffff'),
      ).snapshot();
      expect(s.publishedSha, startsWith('abcdef'));
      expect(s.gaps, contains(Gap.stale));
    });
  });

  group('components', () {
    late PrSnapshot s;
    setUp(() async => s = await FixtureHttp().snapshot());

    test('resolveComponent by id, title and class', () {
      expect(s.resolveComponent('ds_button'), 'ds_button');
      expect(s.resolveComponent('DS_BUTTON'), 'ds_button');
      expect(s.resolveComponent('DsButton'), 'ds_button');
      expect(s.resolveComponent(' DsCard '), 'ds_card');
      expect(s.resolveComponent('nope'), isNull);
    });

    test('componentIds leaves out what is not in the manifest', () {
      expect(s.componentIds, ['ds_button', 'ds_card']);
      expect(s.impact?['components'], contains('internal_helper'));
      expect(s.componentIds, isNot(contains('internal_helper')));
      expect(s.resolveComponent('internal_helper'), isNull);
    });
  });

  test('studioUrl has the same query as StudioLinks.compare', () async {
    final s = await FixtureHttp().snapshot();
    final u = Uri.parse(s.studioUrl(component: 'ds_card', story: 'basic'));
    expect('${u.scheme}://${u.host}${u.path}', 'https://acme.github.io/ds/');
    expect(u.queryParameters, {
      'compare': '1',
      'component': 'ds_card',
      'story': 'basic',
      'base': 'main',
      'head': fixtureSlug,
      'vbase': '111111111111',
      'vhead': 'abcdef123456',
      'changed': 'ds_button,ds_card',
      'pr': '12',
      'repo': 'acme/ds',
      'mode': 'diff',
    });
    final first = Uri.parse(s.studioUrl()).queryParameters;
    expect(first['component'], 'ds_button');
    expect(first.containsKey('story'), isFalse);
  });
}
