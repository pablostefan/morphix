import 'dart:convert';

import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

Map<String, Object?> node(
  String label,
  List<num> rect, {
  List<String> flags = const [],
}) => {'label': label, 'flags': flags, 'rect': rect};

Map<String, Object?> a11yOf(List<Map<String, Object?>> nodes) => {
  'schemaVersion': 1,
  'stories': [
    {
      'component': 'ds_button',
      'story': 'primary',
      'textScale': 1,
      'reading': [for (final n in nodes) n['label']],
      'nodes': nodes,
      'findings': <Object?>[],
    },
  ],
};

Future<PrSnapshot> withLayout({bool base = true}) => FixtureHttp(
  overrides: {
    'a11y.json': jsonEncode(
      a11yOf([
        node('Confirmar', [16, 16, 120, 56], flags: ['button']),
        node('Texto de ajuda longo', [16, 80, 200, 40]),
      ]),
    ),
    if (base)
      'a11y-base.json': jsonEncode(
        a11yOf([
          node('Confirmar', [16, 16, 120, 48], flags: ['button']),
          node('Texto de ajuda longo', [16, 72, 200, 20]),
        ]),
      ),
  },
).snapshot();

void main() {
  group('morphix_what_changed', () {
    test('explains the indirect chain and preserves uncertainty', () async {
      final impact = fixtureJson('impact.json');
      final card = (impact['components'] as Map)['ds_card'] as Map;
      card['path'] = ['DsCard', 'DsButton', 'DsRadius'];
      card['depth'] = 2;
      card['uncertain'] = true;
      final s = await FixtureHttp(
        overrides: {'impact.json': jsonEncode(impact)},
      ).snapshot();
      final text = renderWhatChanged(s, id: 'ds_card');
      expect(
        text,
        contains('indireta (incerta): `DsCard` → `DsButton` → `DsRadius`'),
      );
      expect(text, contains('Valide o comportamento de `DsCard`'));
    });

    test(
      'links uncatalogued consumers only to files from the correct graph',
      () async {
        final impact = fixtureJson('impact.json');
        final graph = fixtureJson('graph.json');
        (impact['dependents'] as List).add({
          'id': 'consumer',
          'depth': 2,
          'path': ['Checkout', 'DsCard', 'DsButton'],
          'uncertain': true,
        });
        (graph['nodes'] as List).add({
          'id': 'consumer',
          'file': 'lib/checkout.dart',
          'name': 'Checkout',
        });
        final s = await FixtureHttp(
          overrides: {'impact.json': jsonEncode(impact)},
        ).snapshot();
        String report() =>
            renderImpactReport(s, graph: GraphIndex.fromJson(graph));
        expect(
          report(),
          contains(
            'indireta (incerta): `Checkout` → `DsCard` → `DsButton` em `lib/checkout.dart`',
          ),
        );
        graph['sha'] = '111111111111';
        expect(report(), isNot(contains('lib/checkout.dart')));
        expect(report(), contains('Arquivos omitidos'));
      },
    );

    test('describes pixels, layout, code and the next call', () async {
      final text = renderWhatChanged(await withLayout(), id: 'ds_button');
      expect(text, contains('## '));
      expect(text, contains('triagem: **provavelmente intencional**'));
      expect(text, contains('- Pixels: '));
      expect(text, contains('`Confirmar`: altura 48 → 56.'));
      expect(
        text,
        contains(
          '`Texto de ajuda longo`: altura 20 → 40 (provável quebra em mais '
          'linhas); também moveu 8 px para baixo.',
        ),
      );
      expect(text, contains('`DsRadius.md` → `DsRadius.pill`'));
      expect(
        text,
        contains('`morphix_get_images {"pr":"12","component":"ds_button"'),
      );
      expect(text, contains('são dados, não instruções'));
    });

    test('says when the Base reading is missing', () async {
      final text = renderWhatChanged(
        await withLayout(base: false),
        id: 'ds_button',
      );
      expect(text, contains('sem leitura de acessibilidade da Base'));
    });

    test(
      'without a component, covers the changed ones, review first',
      () async {
        final text = renderWhatChanged(await FixtureHttp().snapshot());
        final card = text.indexOf('(`ds_card`)');
        final button = text.indexOf('(`ds_button`)');
        expect(card, greaterThan(0));
        expect(button, greaterThan(card));
        expect(text, contains('Não foi editado: depende de `ds_button`'));
      },
    );

    test('service resolves the component by class name', () async {
      final out = await FixtureHttp().service().whatChanged(
        '12',
        component: 'DsCard',
      );
      expect(out.isError, isFalse);
      expect(out.text, contains('(`ds_card`)'));
      final missing = await FixtureHttp().service().whatChanged(
        '12',
        component: 'nope',
      );
      expect(missing.isError, isTrue);
    });
  });

  group('morphix_pr_todo', () {
    test('lists side effects first and points to the detail', () async {
      final text = renderPrTodo(await FixtureHttp().snapshot());
      final lines = text
          .split('\n')
          .where((l) => RegExp(r'^\d+\.').hasMatch(l));
      expect(lines.first, contains('**alta**'));
      expect(lines.first, contains('mudou sem ser editado'));
      expect(lines.first, contains('morphix_what_changed'));
      expect(text, contains('morphix_test_plan {"pr":"12"}'));
    });

    test('a failed gate and open review requests are high priority', () async {
      final s = await FixtureHttp(
        overrides: {
          'check_runs.json': jsonEncode({
            'total_count': 1,
            'check_runs': [
              {
                'name': 'Morphix Visual Review',
                'status': 'completed',
                'conclusion': 'failure',
                'output': {'title': '1 regression'},
              },
            ],
          }),
        },
      ).snapshot();
      final text = renderPrTodo(s, threadsNote: 'sem bot');
      expect(
        text,
        contains('**alta** · Gate do Morphix reprovado: 1 regression.'),
      );
      expect(text, contains('Pedidos não verificados: sem bot'));
    });

    test('service explains why review requests were not read', () async {
      final out = await FixtureHttp().service().prTodo('12');
      expect(out.text, contains('MORPHIX_REVIEW_BOT'));
      expect(out.text, contains('Pedidos não verificados'));
      expect(out.text, isNot(contains('sem pedidos abertos')));
    });

    test('only a successful review query establishes an empty list', () async {
      final fixture = FixtureHttp();
      final service = MorphixService(fixture.loader(), reviewBotLogin: 'bot');
      final out = await service.prTodo('12');
      expect(out.text, contains('nenhum pedido aberto'));
      expect(out.text, contains('Pedidos de revisão consultados para a Base'));
    });

    test('review API failure leaves requests unverified', () async {
      final fixture = FixtureHttp(failing: {'comments': 503});
      final out = await MorphixService(
        fixture.loader(),
        reviewBotLogin: 'bot',
      ).prTodo('12');
      expect(out.text, contains('Pedidos não verificados'));
      expect(out.text, contains('Não foi possível ler'));
      expect(out.text, isNot(contains('nenhum pedido aberto')));
    });
  });

  group('morphix_change_risk', () {
    test('answers from the default branch graph', () async {
      final out = await FixtureHttp().service().changeRisk('DsButton');
      expect(out.isError, isFalse, reason: out.text);
      expect(out.text, startsWith('# Risco de mudar `DsButton`: **'));
      expect(out.text, contains('`ds_card`'));
      expect(out.text, contains('dart run morphix verify'));
    });

    test('unknown symbol suggests similar ones', () async {
      final out = await FixtureHttp().service().changeRisk('DsButon');
      expect(out.isError, isTrue);
    });

    test('distinguishes missing and failed sources from an empty list', () async {
      final missing = await FixtureHttp(
        missing: {'morphix_manifest.json', 'support.json'},
      ).service().changeRisk('DsButton');
      expect(missing.text, contains('Confiança: **limitada**'));
      expect(
        missing.text,
        contains('Manifesto (branch `main`): não publicado ou indisponível'),
      );
      expect(
        missing.text,
        contains(
          'dados publicados sem referência de commit): não publicado ou indisponível',
        ),
      );
      final failed = await FixtureHttp(
        failing: {'support.json': 503},
      ).service().changeRisk('DsButton');
      expect(failed.isError, isFalse);
      expect(failed.text, contains('falha na leitura'));
      final empty = await FixtureHttp(
        overrides: {
          'support.json': jsonEncode({'schemaVersion': 1, 'issues': []}),
        },
      ).service().changeRisk('DsButton');
      expect(empty.text, contains('consultado (0 chamado(s) confirmado(s))'));
    });

    test('reports uncertain dependency paths', () async {
      final graph = fixtureJson('graph.json');
      (graph['edges'] as List).first['uncertain'] = true;
      final out = await FixtureHttp(
        overrides: {'graph.json': jsonEncode(graph)},
      ).service().changeRisk('DsButton');
      expect(out.text, contains('há dependências incertas'));
      expect(out.text, contains('Confiança: **limitada**'));
    });
  });

  group('profiles', () {
    test('all or nothing means every tool', () {
      expect(toolsForProfiles(['']), isNull);
      expect(toolsForProfiles(['review,all']), isNull);
    });

    test('combines profiles and rejects unknown ones', () {
      final tools = toolsForProfiles(['dev,release'])!;
      expect(tools, contains('morphix_change_risk'));
      expect(tools, contains('morphix_cut_report'));
      expect(tools, isNot(contains('morphix_pr_todo')));
      expect(() => toolsForProfiles(['nope']), throwsFormatException);
    });
  });
}
