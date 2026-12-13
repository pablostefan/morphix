import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_cross.dart';
import 'package:morphix/src/ci/ci_graph.dart';
import 'package:morphix/src/ci/ci_impact.dart';

/// `DsSpacing` (token) changed: ds_button and ds_card depend on it at depth
/// 1, ds_chip at depth 2, ds_menu through a widget picked at runtime.
GraphImpact _tokenImpact({List<Map<String, Object?>> globals = const []}) =>
    GraphImpact.fromJson({
      'schemaVersion': 1,
      'baseAvailable': true,
      'maxDepth': 3,
      'changed': [
        {
          'id': 'package:ds/src/tokens/ds_spacing.dart#DsSpacing',
          'name': 'DsSpacing',
          'kind': 'token',
          'change': 'modified',
        },
      ],
      'globals': globals,
      'components': {
        'ds_button': {
          'role': 'dependent',
          'via': ['DsSpacing'],
          'path': ['DsButton', 'DsSpacing'],
          'depth': 1,
        },
        'ds_card': {
          'role': 'dependent',
          'via': ['DsSpacing'],
          'path': ['DsCard', 'DsSpacing'],
          'depth': 1,
        },
        'ds_chip': {
          'role': 'dependent',
          'via': ['DsSpacing'],
          'path': ['DsChip', 'DsSpacing'],
          'depth': 2,
        },
        'ds_menu': {
          'role': 'dependent',
          'via': ['DsSpacing'],
          'path': ['DsMenu', 'DsSpacing'],
          'depth': 1,
          'uncertain': true,
        },
      },
    });

Map<String, Object?> _report(Map<String, Map<String, Object?>> comps) => {
      'schemaVersion': 1,
      'components': comps,
    };

void main() {
  group('crossImpact', () {
    test('classifies changed, same, unverified and unexpected', () {
      final cross = crossImpact(
        _tokenImpact(),
        _report({
          'ds_button': {'status': 'changed', 'totalStories': 2},
          'ds_card': {'status': 'unchanged', 'totalStories': 2},
          'ds_menu': {'status': 'unchanged', 'totalStories': 0},
          'ds_badge': {'status': 'changed', 'totalStories': 1},
          'ds_tag': {'status': 'unchanged', 'totalStories': 1},
        }),
      )!;
      expect(cross.visual, {
        'ds_badge': ImpactVisuals.unexpected,
        'ds_button': ImpactVisuals.changed,
        'ds_card': ImpactVisuals.same,
        'ds_chip': ImpactVisuals.unverified, // not in the report
        'ds_menu': ImpactVisuals.unverified, // no story
      });
      expect(cross.unexpected, ['ds_badge']);
      expect(cross.count(ImpactVisuals.unverified), 2);
    });

    test('added and removed are pixel changes, never unexpected', () {
      final cross = crossImpact(
        _tokenImpact(),
        _report({
          'ds_button': {'status': 'added'},
          'ds_new': {'status': 'added'},
          'ds_old': {'status': 'removed'},
        }),
      )!;
      expect(cross.visual['ds_button'], ImpactVisuals.changed);
      expect(cross.visual.containsKey('ds_new'), isFalse);
      expect(cross.visual.containsKey('ds_old'), isFalse);
    });

    test('is null without a visual report', () {
      expect(crossImpact(_tokenImpact(), null), isNull);
    });

    test('global readers are in the impact set', () {
      final impact = _tokenImpact(
        globals: [
          {
            'id': 'morphix:theme',
            'name': 'Theme',
            'reason': 'changed',
            'components': ['ds_badge'],
          },
        ],
      );
      expect(impactRoleOf(impact, 'ds_badge'), ImpactRoles.global);
      expect(impactRoleOf(impact, 'ds_tag'), isNull);
      final cross = crossImpact(
        impact,
        _report({
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      )!;
      expect(cross.visual['ds_badge'], ImpactVisuals.changed);
      expect(cross.unexpected, isEmpty);
    });
  });

  group('role none', () {
    test('an entry with role none is outside the impact set', () {
      final impact = GraphImpact.fromJson({
        'schemaVersion': 1,
        'components': {
          'ds_x': {'role': 'none'},
          'ds_a': {
            'role': 'dependent',
            'via': ['DsSpacing'],
            'depth': 1,
          },
        },
      });
      expect(impactRoleOf(impact, 'ds_x'), isNull);
      expect(impactRoleOf(impact, 'ds_a'), ImpactRoles.dependent);
      expect(impactSetIds(impact), ['ds_a']);
    });
  });

  group('review', () {
    test('axis counters and component entries carry the cross-check', () {
      final impact = _tokenImpact();
      final cross = crossImpact(
        impact,
        _report({
          'ds_button': {'status': 'changed', 'totalStories': 2},
          'ds_card': {'status': 'unchanged', 'totalStories': 2},
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      final axis = impactReviewAxis(impact, cross: cross).data;
      expect(axis['visuallyConfirmed'], 1);
      expect(axis['visuallySame'], 1);
      expect(axis['unverified'], 2);
      expect(axis['unexpected'], 1);
      final comps = impactReviewComponents(impact, cross: cross);
      expect(comps['ds_button']!['visual'], ImpactVisuals.changed);
      expect(comps['ds_badge'], {
        'role': ImpactRoles.none,
        'via': <String>[],
        'path': <String>[],
        'depth': 0,
        'visual': ImpactVisuals.unexpected,
      });
    });

    test('a global reader missing from components gets role global', () {
      final impact = _tokenImpact(
        globals: [
          {
            'id': 'morphix:theme',
            'name': 'Theme',
            'reason': 'changed',
            'components': ['ds_badge'],
          },
          {
            'id': 'morphix:brand',
            'name': 'Brand',
            'reason': 'dependent',
            'components': ['ds_badge', 'ds_tag'],
          },
        ],
      );
      final cross = crossImpact(
        impact,
        _report({
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      final comps = impactReviewComponents(impact, cross: cross);
      expect(comps['ds_badge'], {
        'role': ImpactRoles.global,
        'via': ['Theme', 'Brand'],
        'path': <String>[],
        'depth': 0,
        'visual': ImpactVisuals.changed,
      });
      expect(comps['ds_tag']!['via'], ['Brand']);
      expect(comps['ds_tag']!['visual'], ImpactVisuals.unverified);
    });

    test('without the cross-check the review is the G1 one', () {
      final impact = _tokenImpact();
      expect(
        impactReviewAxis(impact).data.keys,
        unorderedEquals(['changed', 'dependents', 'global', 'baseAvailable']),
      );
      expect(
        impactReviewComponents(
          impact,
        ).values.every((c) => !c.containsKey('visual')),
        isTrue,
      );
    });
  });

  group('planAffectedScope', () {
    test('compares the git-changed components and the impact set', () {
      final plan = planAffectedScope(
        impact: _tokenImpact(),
        gitChanged: ['ds_new'],
        packageFiles: ['lib/src/tokens/ds_spacing.dart', 'README.md'],
      );
      expect(plan.scope, 'affected');
      expect(plan.widenedBy, isNull);
      expect(plan.direct, [
        'ds_button',
        'ds_card',
        'ds_chip',
        'ds_menu',
        'ds_new',
      ]);
    });

    test('a global change compares all, or only its readers', () {
      final impact = _tokenImpact(
        globals: [
          {
            'id': 'morphix:theme',
            'name': 'Theme',
            'reason': 'changed',
            'components': ['ds_badge'],
          },
        ],
      );
      final all = planAffectedScope(
        impact: impact,
        gitChanged: const [],
        packageFiles: const [],
      );
      expect(all.scope, 'all');
      expect(all.widenedBy, AffectedWidening.global);
      final readers = planAffectedScope(
        impact: impact,
        gitChanged: const [],
        packageFiles: const [],
        onGlobal: 'readers',
      );
      expect(readers.scope, 'affected');
      expect(readers.direct, contains('ds_badge'));
    });

    test('a file the graph cannot see compares all', () {
      final plan = planAffectedScope(
        impact: _tokenImpact(),
        gitChanged: const [],
        packageFiles: ['lib/a.dart', 'pubspec.lock'],
      );
      expect(plan.scope, 'all');
      expect(plan.widenedBy, AffectedWidening.blindFile);
      expect(plan.blindFile, 'pubspec.lock');
    });

    test('isGraphBlindFile', () {
      expect(isGraphBlindFile('pubspec.yaml'), isTrue);
      expect(isGraphBlindFile('assets/logo.png'), isTrue);
      expect(isGraphBlindFile('fonts/Inter.ttf'), isTrue);
      expect(isGraphBlindFile('lib/src/ds_button.dart'), isFalse);
      expect(isGraphBlindFile('test/golden/a.png'), isFalse);
      expect(isGraphBlindFile('CHANGELOG.md'), isFalse);
      expect(isGraphBlindFile('.gitignore'), isFalse);
      expect(isGraphBlindFile('analysis_options.yaml'), isFalse);
    });
  });

  group('Impact block', () {
    test('without cross-check and diagram it is the G1 block', () {
      final d = buildImpactDetails(_tokenImpact())!;
      expect(d.summary, 'Impacto (4 dependentes)');
      expect(
        d.render(60000),
        'Alterado: `DsSpacing`\n\n'
        '- **ds_button** (`ds_button`) por DsSpacing: DsButton → DsSpacing\n'
        '- **ds_card** (`ds_card`) por DsSpacing: DsCard → DsSpacing\n'
        '- **ds_chip** (`ds_chip`) por DsSpacing: DsChip → DsSpacing\n\n'
        '<details><summary>Possivelmente afetados (widget selecionado em tempo de execução): 1'
        '</summary>\n\n'
        '- **ds_menu** (`ds_menu`) por DsSpacing: DsMenu → DsSpacing\n\n'
        '</details>',
      );
    });

    test('splits visually affected from no visual change', () {
      final impact = _tokenImpact();
      final cross = crossImpact(
        impact,
        _report({
          'ds_button': {'status': 'changed', 'totalStories': 2},
          'ds_card': {'status': 'unchanged', 'totalStories': 2},
          'ds_menu': {'status': 'changed', 'totalStories': 1},
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      final d = buildImpactDetails(
        impact,
        cross: cross,
        titles: {'ds_badge': 'Badge'},
      )!;
      expect(
        d.summary,
        'Impacto (4 dependentes, 2 com alteração nos pixels, 1 sem relação no grafo)',
      );
      final body = d.render(60000);
      expect(
        body,
        startsWith('**Pixels alterados sem relação no grafo:** **Badge** '),
      );
      expect(
        body,
        contains(
          '**Afetados visualmente (2):**\n'
          '- **ds_button** (`ds_button`) por DsSpacing: DsButton → DsSpacing\n'
          '- **ds_menu** (`ds_menu`) por DsSpacing: DsMenu → DsSpacing',
        ),
      );
      expect(
        body,
        contains(
          '**Sem alteração visual (1):**\n'
          '- **ds_card** (`ds_card`) por DsSpacing: DsCard → DsSpacing',
        ),
      );
      expect(body, contains('**Não comparados (1):**\n- **ds_chip**'));
      // The uncertain dependent whose pixels changed is no longer folded.
      expect(body, isNot(contains('Possibly affected')));
    });

    test('a change without an edge alone still shows the block', () {
      final impact = GraphImpact.fromJson({'schemaVersion': 1});
      final cross = crossImpact(
        impact,
        _report({
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      final d = buildImpactDetails(impact, cross: cross)!;
      expect(d.summary, contains('1 sem relação no grafo'));
      expect(buildImpactDetails(impact), isNull);
    });

    test('the summary counts global readers and their pixel changes', () {
      final impact = _tokenImpact(
        globals: [
          {
            'id': 'morphix:theme',
            'name': 'Theme',
            'reason': 'changed',
            'components': ['ds_badge'],
          },
        ],
      );
      final cross = crossImpact(
        impact,
        _report({
          'ds_button': {'status': 'changed', 'totalStories': 1},
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      final d = buildImpactDetails(impact, cross: cross)!;
      expect(
        d.summary,
        'Impacto (5 componentes afetados, alteração global, 2 com alteração nos pixels)',
      );
    });

    test('with a short budget the change without an edge stays first', () {
      final impact = _tokenImpact();
      final cross = crossImpact(
        impact,
        _report({
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      final d = buildImpactDetails(
        impact,
        cross: cross,
        titles: {'ds_badge': 'Badge'},
      )!;
      final full = d.render(60000);
      final short = d.render(300);
      expect(short.length, lessThanOrEqualTo(300));
      expect(short.length, lessThan(full.length));
      expect(
        short,
        startsWith('**Pixels alterados sem relação no grafo:** **Badge** '),
      );
      expect(short, contains('Alterado: `DsSpacing`'));
      expect(short, contains('…e mais'));
      expect(short, isNot(contains('ds_chip')));
    });

    test('the diagram is dropped first when the budget is short', () {
      final impact = _tokenImpact();
      final d = buildImpactDetails(impact, mermaid: true)!;
      expect(d.render(60000), startsWith('```mermaid\nflowchart LR\n'));
      final short = d.render(buildImpactDetails(impact)!.render(60000).length);
      expect(short, isNot(contains('```mermaid')));
      expect(short, contains('- **ds_card**'));
    });
  });

  group('Mermaid', () {
    test('snapshot with the cross-check', () {
      final impact = _tokenImpact();
      final cross = crossImpact(
        impact,
        _report({
          'ds_button': {'status': 'changed', 'totalStories': 2},
          'ds_card': {'status': 'unchanged', 'totalStories': 2},
          'ds_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      expect(
        buildImpactMermaid(
          impact,
          cross: cross,
          titles: {'ds_button': 'Button'},
        ),
        '```mermaid\n'
        'flowchart LR\n'
        '  n0["DsSpacing"]\n'
        '  n1["ds_badge (sem rela#231;#227;o)"]\n'
        '  n2["Button"]\n'
        '  n3["ds_card"]\n'
        '  n4["ds_menu"]\n'
        '  n5["ds_chip"]\n'
        '  n0 --> n2\n'
        '  n0 --> n3\n'
        '  n0 -.-> n4\n'
        '  n0 --> n5\n'
        '  classDef source stroke-width:3px\n'
        '  classDef pixels fill:#ffebe9,stroke:#cf222e,color:#1f2328\n'
        '  classDef same fill:#f6f8fa,stroke:#8c959f,color:#57606a\n'
        '  classDef unverified fill:#ffffff,stroke:#8c959f,color:#57606a,'
        'stroke-dasharray:4 3\n'
        '  classDef unexpected fill:#ffebe9,stroke:#cf222e,color:#1f2328,'
        'stroke-width:3px,stroke-dasharray:4 3\n'
        '  class n0 source\n'
        '  class n2 pixels\n'
        '  class n3 same\n'
        '  class n4,n5 unverified\n'
        '  class n1 unexpected\n'
        '```\n\n'
        'Borda grossa: alterado nesta PR · vermelho: pixels alterados · cinza: '
        'sem alteração visual · tracejado: não comparado.',
      );
    });

    test('at most 15 nodes, the last one says how many were left out', () {
      final impact = GraphImpact.fromJson({
        'schemaVersion': 1,
        'components': {
          for (var i = 0; i < 30; i++)
            'c${i.toString().padLeft(2, '0')}': {
              'role': 'dependent',
              'via': ['DsSpacing'],
              'depth': 1,
            },
        },
      });
      final text = buildImpactMermaid(impact)!;
      final nodes = RegExp(r'^  (n\d+|more)\[', multiLine: true);
      expect(nodes.allMatches(text), hasLength(15));
      expect(text, contains('  more["+mais 17"]'));
    });

    test('the unexpected node survives the 15-node cap', () {
      final impact = GraphImpact.fromJson({
        'schemaVersion': 1,
        'components': {
          for (var i = 0; i < 30; i++)
            'c${i.toString().padLeft(2, '0')}': {
              'role': 'dependent',
              'via': ['DsSpacing'],
              'depth': 1,
            },
        },
      });
      final cross = crossImpact(
        impact,
        _report({
          'zz_badge': {'status': 'changed', 'totalStories': 1},
        }),
      );
      final text = buildImpactMermaid(impact, cross: cross)!;
      final nodes = RegExp(r'^  (n\d+|more)\[', multiLine: true);
      expect(nodes.allMatches(text), hasLength(15));
      expect(text, contains('["zz_badge (sem rela#231;#227;o)"]'));
      expect(text, contains('  more["+mais 18"]'));
      expect(text, contains('classDef unexpected'));
    });

    test('a global node is labelled with its reader count', () {
      final impact = _tokenImpact(
        globals: [
          {
            'id': 'morphix:theme',
            'name': 'Theme',
            'reason': 'changed',
            'components': ['ds_badge', 'ds_tag'],
          },
        ],
      );
      final text = buildImpactMermaid(impact)!;
      expect(text, contains('["Theme (global, 2 componentes)"]'));
    });

    test('the legend without a cross-check only explains the border', () {
      final text = buildImpactMermaid(_tokenImpact())!;
      expect(text, endsWith('```\n\nBorda grossa: alterado nesta PR.'));
    });

    test('only global nodes give no diagram', () {
      final impact = GraphImpact.fromJson({
        'schemaVersion': 1,
        'globals': [
          {
            'id': 'morphix:theme',
            'name': 'Theme',
            'reason': 'changed',
            'components': ['ds_badge'],
          },
        ],
      });
      expect(buildImpactMermaid(impact), isNull);
      expect(buildImpactDetails(impact, mermaid: true), isNotNull);
    });

    test('labels cannot break out of the label or the fence', () {
      expect(
        mermaidLabel('a"]; click n0 call x()\n```<b>'),
        'a#34;#93;#59; click n0 call x() #96;#96;#96;#60;b#62;',
      );
      expect(mermaidLabel('x' * 60), hasLength(40 + '#8230;'.length - 1));
    });

    test('auto renders on GitHub and GitLab only', () {
      expect(impactMermaidEnabled('auto', CiProvider.github), isTrue);
      expect(impactMermaidEnabled('auto', CiProvider.gitlab), isTrue);
      expect(impactMermaidEnabled('auto', CiProvider.azure), isFalse);
      expect(impactMermaidEnabled('always', CiProvider.azure), isTrue);
      expect(impactMermaidEnabled('never', CiProvider.github), isFalse);
    });
  });
}
