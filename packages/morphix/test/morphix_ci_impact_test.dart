import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_report.dart';

const _button = {
  'id': 'package:ds/button.dart#DsButton',
  'name': 'DsButton',
  'kind': 'widget',
  'change': 'modified',
  'component': 'ds_button',
};

Map<String, Object?> _dependent(
  String via, {
  int depth = 1,
  bool uncertain = false,
}) =>
    {
      'role': 'dependent',
      'via': [via],
      'path': ['Dep', 'DsButton'],
      'depth': depth,
      if (uncertain) 'uncertain': true,
    };

GraphImpact _impact({
  List<Map<String, Object?>> changed = const [_button],
  List<Map<String, Object?>> globals = const [],
  Map<String, Object?> components = const {},
}) =>
    GraphImpact.fromJson({
      'schemaVersion': 1,
      'baseAvailable': true,
      'maxDepth': 3,
      'changed': changed,
      'dependents': <Object?>[],
      'globals': globals,
      'components': components,
    });

GraphImpact _cardImpact() => _impact(
      components: {
        'ds_button': {
          'role': 'changed',
          'path': ['DsButton'],
          'depth': 0,
        },
        'ds_card': {
          'role': 'dependent',
          'via': ['ds_button'],
          'path': ['DsCard', 'DsButton'],
          'depth': 1,
        },
      },
    );

void main() {
  test('null without impact, dependent or global change', () {
    expect(buildImpactDetails(null), isNull);
    expect(
      buildImpactDetails(
        _impact(
          components: {
            'ds_button': {'role': 'changed', 'depth': 0},
          },
        ),
      ),
      isNull,
    );
  });

  test('DsButton changed lists DsCard via ds_button', () {
    final d = buildImpactDetails(_cardImpact(), titles: {'ds_card': 'Card'})!;
    expect(d.block, CommentBlock.impact);
    expect(d.summary, 'Impacto (1 dependente)');
    expect(d.items, 1);
    final body = d.render(2000);
    expect(body, contains('Alterado: `DsButton`'));
    expect(
      body,
      contains('- **Card** (`ds_card`) por ds_button: DsCard → DsButton'),
    );
    expect(
      buildImpactDetails(_cardImpact())!.render(2000),
      contains('- **ds_card** (`ds_card`) por ds_button'),
    );
  });

  test('a changed theme is a single Global change line', () {
    final d = buildImpactDetails(
      _impact(
        changed: const [],
        globals: [
          {
            'id': 'package:ds/theme.dart#DsTheme',
            'name': 'DsTheme',
            'reason': 'changed',
            'path': ['DsTheme'],
            'components': ['a', 'b', 'c'],
          },
        ],
        components: {
          for (final id in ['a', 'b', 'c']) id: {'role': 'global', 'depth': 1},
        },
      ),
    )!;
    expect(d.summary, 'Impacto (3 componentes afetados, alteração global)');
    expect(d.items, 3);
    final body = d.render(2000);
    expect(
      body,
      '**Alteração global:** `DsTheme` foi alterado, afetando a, b, c.',
    );
    expect(body, isNot(contains('- **')));
  });

  test('a token reaching the theme names the path', () {
    final d = buildImpactDetails(
      _impact(
        globals: [
          {
            'id': 'package:ds/theme.dart#DsTheme',
            'name': 'DsTheme',
            'reason': 'dependent',
            'path': ['DsTheme', 'DsSpacing'],
            'components': ['ds_badge', 'ds_card'],
          },
        ],
        components: {
          'ds_card': _dependent('ds_button'),
          'ds_badge': {'role': 'global', 'depth': 2},
        },
      ),
    )!;
    expect(d.summary, 'Impacto (2 componentes afetados, alteração global)');
    final body = d.render(2000);
    expect(
      body,
      contains(
        '**Alteração global:** `DsTheme` alcança `DsSpacing` '
        '(DsTheme ← DsSpacing), afetando ds_badge, ds_card.',
      ),
    );
    expect(body, contains('(`ds_card`)'));
  });

  group('theme and the tokens it reads changed', () {
    final impact = _impact(
      changed: const [
        _button,
        {'id': 'ds/theme.dart#DsTheme', 'name': 'DsTheme', 'global': true},
        {'id': 'ds/radius.dart#DsRadius', 'name': 'DsRadius'},
        {'id': 'ds/spacing.dart#DsSpacing', 'name': 'DsSpacing'},
      ],
      globals: [
        {
          'id': 'ds/theme.dart#DsTheme',
          'name': 'DsTheme',
          'reason': 'changed',
          'path': ['DsTheme'],
          'components': ['ds_badge', 'ds_button', 'ds_card'],
          'feeders': ['DsRadius', 'DsSpacing'],
        },
      ],
      components: {
        'ds_badge': {'role': 'global', 'depth': 2},
        'ds_button': {'role': 'changed', 'depth': 0},
        'ds_card': {
          'role': 'dependent',
          'via': ['DsSpacing', 'ds_button'],
          'path': ['DsCard', 'DsSpacing'],
          'depth': 1,
        },
      },
    );
    const titles = {
      'ds_badge': 'Ds Badge',
      'ds_button': 'Ds Button',
      'ds_card': 'Ds Card',
    };

    test('the global line names the feeders and every component', () {
      final d = buildImpactDetails(impact, titles: titles)!;
      expect(d.summary, 'Impacto (3 componentes afetados, alteração global)');
      expect(d.items, 3);
      expect(
        d.render(2000),
        '**Alteração global:** `DsTheme` foi alterado (alimentado por `DsRadius`, '
        '`DsSpacing`), afetando Ds Badge, Ds Button, Ds Card.\n\n'
        'Alterado: `DsButton`, `DsTheme`, `DsRadius`, `DsSpacing`\n\n'
        '- **Ds Card** (`ds_card`) por DsSpacing, ds_button: '
        'DsCard → DsSpacing',
      );
    });

    test('the feeders survive onlyComponents', () {
      final g = impact.onlyComponents({'ds_card'}).globals.single;
      expect(g.feeders, ['DsRadius', 'DsSpacing']);
      expect(g.components, ['ds_card']);
    });

    test('more than six components list six and count the rest', () {
      final ids = [for (var i = 1; i <= 8; i++) 'c$i'];
      final body = buildImpactDetails(
        _impact(
          changed: const [],
          globals: [
            {
              'id': 'ds/theme.dart#DsTheme',
              'name': 'DsTheme',
              'reason': 'changed',
              'path': ['DsTheme'],
              'components': ids,
            },
          ],
          components: {
            for (final id in ids) id: {'role': 'global', 'depth': 1},
          },
        ),
      )!
          .render(2000);
      expect(
        body,
        '**Alteração global:** `DsTheme` foi alterado, afetando '
        'c1, c2, c3, c4, c5, c6, e mais 2.',
      );
    });
  });

  test('uncertain dependents go to the folded sub-block', () {
    final body = buildImpactDetails(
      _impact(
        components: {
          'ds_card': _dependent('ds_button'),
          'ds_helper': _dependent('ds_button', uncertain: true),
        },
      ),
    )!
        .render(2000);
    final fold = body.indexOf(
      '<details><summary>Possivelmente afetados (widget selecionado em tempo de execução): 1'
      '</summary>',
    );
    expect(fold, greaterThan(0));
    expect(body.indexOf('(`ds_card`)'), lessThan(fold));
    expect(body.indexOf('(`ds_helper`)'), greaterThan(fold));
  });

  test('render respects the budget', () {
    final d = buildImpactDetails(
      _impact(
        components: {
          for (var i = 0; i < 300; i++)
            'c${i.toString().padLeft(3, '0')}': _dependent('ds_button'),
        },
      ),
    )!;
    expect(d.summary, 'Impacto (300 dependentes)');
    final body = d.render(2000);
    expect(body.length, lessThanOrEqualTo(2000));
    expect(body, endsWith('veja no Morphix Studio.'));
    expect(d.render(10).length, greaterThan(10));
    expect(d.render(0), isNotNull);
  });

  group('in the PR comment', () {
    const ctx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'feat/a',
      sha: 'headsha1234567',
      baseBranch: 'main',
      baseSha: 'basesha1234567',
      prNumber: '5',
      repoSlug: 'o/r',
    );
    const config = MorphixCiConfig(rootDir: '/r');
    final report = <String, Object?>{
      'summary': {
        'changedComponents': 1,
        'changedStories': 1,
        'totalStories': 3,
        'maxContentDiffPercent': 2.5,
      },
      'components': {
        'button': {
          'status': 'changed',
          'maxContentDiffPercent': 2.5,
          'changedStories': 1,
          'totalStories': 3,
        },
      },
    };

    String comment({
      List<CommentDetails> details = const [],
      List<String> notes = const [],
      int maxLength = maxCommentLength,
    }) =>
        buildPrComment(
          ctx: ctx,
          config: config,
          head: [
            {'id': 'button', 'title': 'Button', 'stories': []},
          ],
          base: [
            {'id': 'button', 'title': 'Button', 'stories': []},
          ],
          changes: {'button': ComponentChange.modified},
          report: report,
          verdict: evaluateGate(
            diff: config.diff,
            summary: DiffSummary.fromReport(report),
            approved: false,
          ),
          links: StudioLinks(
            siteUrl: 'https://cdn.example.com/ds',
            ctx: ctx,
            changedIds: const ['button'],
          ),
          notes: notes,
          details: details,
          maxLength: maxLength,
        );

    test('the block comes after the table and before the notes', () {
      final details = [buildImpactDetails(_cardImpact())!];
      final md = comment(details: details, notes: ['a note']);
      expect(md, contains('<details>\n<summary>Impacto (1 dependente)'));
      expect(md, contains('<summary>Impacto (1 dependente)</summary>'));
      expect(md.indexOf('<summary>Impact'), lessThan(md.indexOf('> a note')));
      expect(md.indexOf('<summary>Impact'), greaterThan(md.indexOf('Button')));
    });

    test('becomes the stub when it does not fit', () {
      final details = [buildImpactDetails(_cardImpact())!];
      final full = comment(details: details);
      final stub = comment(details: details, maxLength: full.length - 20);
      expect(stub, contains('1 item(ns), veja no Morphix Studio.'));
      expect(stub, isNot(contains('via ds_button')));
    });

    test('a global change becomes the stub with the affected count', () {
      final details = [
        buildImpactDetails(
          _impact(
            globals: [
              {
                'id': 'ds/theme.dart#DsTheme',
                'name': 'DsTheme',
                'reason': 'changed',
                'path': ['DsTheme'],
                'components': ['a', 'b', 'c'],
              },
            ],
            components: {
              for (final id in ['a', 'b', 'c'])
                id: {'role': 'global', 'depth': 1},
            },
          ),
        )!,
      ];
      final full = comment(details: details);
      final stub = comment(details: details, maxLength: full.length - 20);
      expect(stub, contains('3 item(ns), veja no Morphix Studio.'));
    });

    test('without details the comment is unchanged', () {
      expect(comment(details: const []), comment());
      expect(comment(), isNot(contains('<summary>Impact')));
    });
  });
}
