import 'dart:convert';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

class _BoomLoader extends PrLoader {
  _BoomLoader(PrLoader o)
    : super(project: o.project, github: o.github, store: o.store);

  @override
  Future<PrSnapshot> load(String pr) =>
      throw StateError('secret-token at /home/dev/stack');
}

Map<String, Object?> sub(Map<String, Object?> json, String key) =>
    json[key]! as Map<String, Object?>;

void main() {
  group('a failing preview file degrades, it does not fail', () {
    for (final file in [
      'morphix-review.json',
      'report.json',
      'impact.json',
      'morphix_manifest.json',
    ]) {
      test('503 on $file leaves a notice and the tools still work', () async {
        final http = FixtureHttp(failing: {file: 503});
        final service = http.service();
        for (final out in [
          await service.prSummary('12'),
          await service.impactReport('12'),
          await service.component('12', 'ds_button'),
        ]) {
          expect(out.isError, isFalse, reason: file);
          expect(out.text, contains('Arquivos publicados deixados de fora'));
          expect(out.text, contains(file));
          expect(out.text, contains('503'));
        }
      });
    }

    test('503 on graph.json leaves a notice, dependents says why', () async {
      final http = FixtureHttp(failing: {'graph.json': 503});
      final service = http.service();
      final report = await service.impactReport('12');
      expect(report.isError, isFalse);
      expect(report.text, contains('morphix-graph/graph.json'));
      final dependents = await service.dependents('DsRadius', pr: '12');
      expect(dependents.isError, isTrue);
      expect(dependents.text, contains('503'));
    });

    test('503 on pulls/{n} is still a hard error', () async {
      final out = await FixtureHttp(
        failing: {'pull.json': 503},
      ).service().prSummary('12');
      expect(out.isError, isTrue);
    });

    test('a complete preview has no such notice', () async {
      final out = await FixtureHttp().service().impactReport('12');
      expect(out.text, isNot(contains('deixados de fora')));
    });
  });

  group('schemaVersion other than 1', () {
    for (final file in [
      'morphix-review.json',
      'report.json',
      'impact.json',
      'graph.json',
    ]) {
      test('$file is treated as absent with a notice', () async {
        final json = fixtureJson(file)..['schemaVersion'] = 2;
        final http = FixtureHttp(overrides: {file: jsonEncode(json)});
        final out = await http.service().impactReport('12');
        expect(out.isError, isFalse);
        expect(out.text, contains('schemaVersion 2 não suportado'));
      });
    }
  });

  group('malformed published JSON never crashes a tool', () {
    test('wrong types everywhere', () async {
      final review = fixtureJson('morphix-review.json');
      sub(sub(review, 'axes'), 'visual')
        ..['changedComponents'] = 'many'
        ..['maxPercent'] = {'x': 1};
      sub(sub(review, 'axes'), 'impact')['changed'] = [1];
      final impact = fixtureJson('impact.json');
      final comps = sub(impact, 'components');
      for (final c in comps.values) {
        (c! as Map<String, Object?>)['depth'] = 'deep';
      }
      final report = fixtureJson('report.json');
      for (final c in sub(report, 'components').values) {
        (c! as Map<String, Object?>)['changedStories'] = 'two';
      }
      final graph = fixtureJson('graph.json')
        ..['nodes'] = 'oops'
        ..['edges'] = 7;
      final http = FixtureHttp(
        overrides: {
          'morphix-review.json': jsonEncode(review),
          'impact.json': jsonEncode(impact),
          'report.json': jsonEncode(report),
          'graph.json': jsonEncode(graph),
          'files.json': jsonEncode([
            {
              'filename': 'a.dart',
              'additions': 'x',
              'deletions': null,
              'patch': 5,
            },
          ]),
          'check_runs.json': jsonEncode({
            'check_runs': [5],
          }),
        },
      );
      final service = http.service();
      for (final out in [
        await service.prSummary('12'),
        await service.impactReport('12'),
        await service.component('12', 'ds_button'),
        await service.dependents('DsRadius', pr: '12'),
      ]) {
        expect(out.text, isNot(contains('Erro inesperado')));
      }
      final summary = await service.prSummary('12');
      expect(summary.isError, isFalse);
      expect(summary.text, contains('? componente(s)'));
    });
  });

  test('an unexpected exception is a generic message, no details', () async {
    final service = MorphixService(_BoomLoader(FixtureHttp().loader()));
    for (final out in [
      await service.prSummary('12'),
      await service.impactReport('12'),
      await service.component('12', 'x'),
      await service.dependents('X', pr: '12'),
      await service.images('12', 'x', 'y'),
    ]) {
      expect(out.isError, isTrue);
      expect(out.text, contains('Erro inesperado'));
      expect(out.text, isNot(contains('secret-token')));
      expect(out.text, isNot(contains('/home/dev')));
      expect(out.text, isNot(contains('StateError')));
    }
  });

  group('Studio link encodes published values', () {
    const evil = 'evil id) [x](http://e)';

    test('studioUrl', () async {
      final s = await FixtureHttp().snapshot();
      final url = s.studioUrl(component: evil, story: 'a b)');
      expect(url, isNot(contains(' ')));
      expect(url, isNot(contains(')')));
      expect(Uri.parse(url).queryParameters['component'], evil);
      expect(Uri.parse(url).queryParameters['story'], 'a b)');
    });

    test('rendered links hold no raw id', () async {
      final review = fixtureJson('morphix-review.json');
      final comps = sub(review, 'components');
      comps[evil] = comps.remove('ds_button');
      final http = FixtureHttp(
        overrides: {'morphix-review.json': jsonEncode(review)},
      );
      final out = await http.service().prSummary('12');
      expect(out.text, contains('component=evil+id%29'));
      expect(out.text, isNot(contains('component=evil id')));
    });
  });
}
