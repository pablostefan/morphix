import 'dart:convert';
import 'dart:io';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

void main() {
  FixtureHttp fixture({
    List<String> statuses = const ['new', 'existing'],
    String comparison = 'available',
    bool stale = false,
    bool staleBase = false,
    bool missing = false,
    bool failed = false,
    int skipped = 0,
    int width = 320,
    int? total,
  }) {
    final review =
        jsonDecode(
              File('test/fixtures/pr12/morphix-review.json').readAsStringSync(),
            )
            as Map;
    if (stale) review['sha'] = 'old';
    if (staleBase) review['baseSha'] = 'old';
    final counts = {
      'comparison': comparison,
      'truncated': false,
      'storiesRun': 1,
      'casesRun': 3,
    };
    review['axes']['fuzz'] = {
      ...counts,
      'enabled': true,
      'failed': failed,
      'findings': total ?? statuses.length,
      'newFindings': statuses.where((v) => v == 'new').length,
    };
    final story = {
      'cases': 3,
      'invalid': 0,
      'skippedCases': skipped,
      'findings': [
        for (final status in statuses)
          {
            'status': status,
            'kind': 'overflow',
            'message': 'Falha\n<script>',
            'cases': 1,
            'example': {'label': 'stress', 'width': width, 'textScale': 2},
          },
      ],
    };
    return FixtureHttp(
      overrides: {
        'morphix-review.json': jsonEncode(review),
        if (!missing)
          'fuzz.json': jsonEncode({
            ...counts,
            'schemaVersion': 1,
            'done': true,
            'components': {
              'ds_banner': {
                'stories': {'info': story},
              },
            },
          }),
      },
    );
  }

  test(
    'limits-only change is actionable and includes sanitized reproduction evidence',
    () async {
      final s = await fixture().snapshot();
      expect(renderSummary(s), contains('2 achado(s), 1 novo(s)'));
      expect(
        renderPrTodo(s),
        contains('1 achado(s) novo(s) de limites visuais em `ds_banner`'),
      );
      expect(renderWhatChanged(s), contains('overflow (novo'));
      final detail = renderComponent(s, 'ds_banner');
      expect(detail, contains('preexistente'));
      expect(detail, contains('largura 320, texto 2x'));
      expect(detail, isNot(contains('<script>')));
      expect(renderComponent(s, 'ds_button'), contains('fora da cobertura'));
    },
  );

  test('zero requires a complete comparable run', () async {
    final s = await fixture(statuses: []).snapshot();
    expect(renderSummary(s), contains('0 achado(s), 0 novo(s)'));
    expect(renderPrTodo(s), isNot(contains('limites visuais')));
  });

  test('partial or outdated Base never identifies regressions', () async {
    for (final f in [
      fixture(comparison: 'partial'),
      fixture(comparison: 'unavailable'),
      fixture(staleBase: true),
      fixture(skipped: 1),
      fixture(statuses: ['unknown']),
    ]) {
      final s = await f.snapshot();
      expect(renderPrTodo(s), contains('comparação indisponível'));
      expect(renderComponent(s, 'ds_banner'), contains('sem comparação'));
      expect(renderSummary(s), isNot(contains('achado(s), 0 novo(s)')));
    }
  });

  test(
    'invalid, inconsistent or missing file leaves other axes intact',
    () async {
      for (final f in [
        fixture(width: 0),
        fixture(total: 9),
        fixture(missing: true),
      ]) {
        final s = await f.snapshot();
        expect(renderSummary(s), contains('relatório indisponível'));
        expect(s.hasVisual, isTrue);
      }
    },
  );

  test(
    'no extra request for older previews, stale head or failed CI',
    () async {
      for (final f in [
        FixtureHttp(),
        fixture(stale: true),
        fixture(failed: true),
      ]) {
        final s = await f.snapshot();
        expect(s.fuzz, isNull);
        expect(
          f.requests.any((r) => r.url.path.endsWith('fuzz.json')),
          isFalse,
        );
      }
    },
  );
}
