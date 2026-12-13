import 'dart:convert';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

Map<String, Object?> publishedA11y({
  required List<String> labels,
  List<Map<String, Object?>> findings = const [],
}) => {
  'schemaVersion': 1,
  'stories': [
    {
      'component': 'ds_button',
      'story': 'primary',
      'textScale': 1,
      'reading': labels,
      'nodes': [
        for (final label in labels) {'label': label, 'flags': <String>[]},
      ],
      'findings': findings,
    },
  ],
};

Map<String, Object?> finding(String message, int position) => {
  'kind': 'offscreen',
  'message': message,
  'positions': [position],
};

Future<PrSnapshot> snapshot({
  required Map<String, Object?> head,
  Map<String, Object?>? base,
  bool baseAvailable = true,
  int? newFindings,
  int? readingChanges,
  Set<String> missing = const {},
}) {
  final review = fixtureJson('morphix-review.json');
  (review['axes']! as Map<String, Object?>)['a11y'] = {
    'enabled': true,
    'findings': 1,
    'newFindings': ?newFindings,
    'readingChanges': ?readingChanges,
    'baseAvailable': baseAvailable,
  };
  return FixtureHttp(
    overrides: {
      'morphix-review.json': jsonEncode(review),
      'a11y.json': jsonEncode(head),
      if (base != null) 'a11y-base.json': jsonEncode(base),
    },
    missing: missing,
  ).snapshot();
}

void main() {
  test('summary and component render compared accessibility details', () async {
    final s = await snapshot(
      head: publishedA11y(
        labels: const ['Label', 'Button'],
        findings: [finding('Offscreen control', 2)],
      ),
      base: publishedA11y(
        labels: const ['Label', 'Old button'],
        findings: [finding('Old warning', 2)],
      ),
      newFindings: 1,
      readingChanges: 1,
    );

    expect(
      renderSummary(s),
      contains('1 achado(s), 1 regressão(ões), 1 grupo(s) de regressões'),
    );
    expect(renderSummary(s), contains('1 leitura(s) alterada(s)'));
    expect(
      renderComponent(s, 'ds_button'),
      contains('**Regressão** `offscreen`'),
    );
    expect(
      renderComponent(s, 'ds_button'),
      contains('Leitura removida: Old button'),
    );
    expect(
      renderComponent(s, 'ds_button'),
      contains('Leitura adicionada: Button'),
    );
  });

  test('missing Base report does not invent groups or zero changes', () async {
    final s = await snapshot(
      head: publishedA11y(
        labels: const ['Label', 'Button'],
        findings: [finding('Offscreen control', 2)],
      ),
      missing: {'a11y-base.json'},
    );

    final summary = renderSummary(s);
    final component = renderComponent(s, 'ds_button');
    expect(summary, contains('grupos indisponíveis'));
    expect(summary, contains('novidade indisponível'));
    expect(summary, contains('leitura indisponível'));
    expect(summary, isNot(contains('0 regressão(ões)')));
    expect(component, contains('Relatório da Base indisponível'));
    expect(component, isNot(contains('0 regressão(ões)')));
    expect(component, contains('**Aviso** `offscreen`'));
  });

  test(
    'CI Base unavailable reports unknown novelty and reading changes',
    () async {
      final s = await snapshot(
        head: publishedA11y(
          labels: const ['Label', 'Button'],
          findings: [finding('Offscreen control', 2)],
        ),
        baseAvailable: false,
      );

      expect(
        renderSummary(s),
        contains('novidade desconhecida (sem Base comparável)'),
      );
      expect(renderSummary(s), contains('leitura indisponível'));
      expect(
        renderComponent(s, 'ds_button'),
        contains('Sem relatório da Base'),
      );
    },
  );

  test('invalid Head report degrades with a notice', () async {
    final s = await snapshot(head: {'schemaVersion': 2, 'stories': []});

    expect(
      renderSummary(s),
      contains('Relatório de acessibilidade do Head inválido.'),
    );
    expect(renderComponent(s, 'ds_button'), contains('Head inválido'));
  });

  test('invalid Base report is recorded separately from Head', () async {
    final base = publishedA11y(labels: const ['Label']);
    base['schemaVersion'] = 2;
    final s = await snapshot(
      head: publishedA11y(labels: const ['Label']),
      base: base,
    );

    expect(s.problems, contains('Base ${PublishedFiles.a11y}'));
    expect(s.problems, isNot(contains(PublishedFiles.a11y)));
    expect(
      renderComponent(s, 'ds_button'),
      contains('Relatório da Base inválido'),
    );
  });
}
