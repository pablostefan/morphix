import 'package:morphix_mcp/src/governance.dart';
import 'package:test/test.dart';

void main() {
  final bundle = <String, Object?>{
    'reports': [
      {
        'label': 'RC1',
        'scope': '',
        'modules': [
          {
            'path': 'a',
            'team': 'checkout',
            'usages': 1,
            'candidates': 0,
            'files': 1,
            'deprecated': 2,
          },
          {
            'path': 'b',
            'usages': 1,
            'candidates': 0,
            'files': 1,
            'deprecated': 0,
          },
        ],
        'findings': <Map<String, Object?>>[],
      },
      {
        'label': 'RC2',
        'scope': '',
        'baseLabel': 'RC1',
        'modules': [
          {
            'path': 'a',
            'team': 'checkout',
            'usages': 2,
            'candidates': 1,
            'files': 1,
            'deprecated': 1,
            'delta': {'usages': 1, 'candidates': 1},
          },
          {
            'path': 'b',
            'usages': 1,
            'candidates': 0,
            'files': 1,
            'deprecated': 0,
            'delta': {'usages': 0, 'candidates': 0},
          },
        ],
        'findings': [
          {
            'module': 'a',
            'file': 'a/main.dart',
            'line': 4,
            'column': 2,
            'rule': 'deprecated',
            'value': 'Old.widget',
          },
          {
            'module': 'a',
            'file': 'a/main.dart',
            'line': 5,
            'column': 2,
            'rule': 'color',
            'value': 'Color',
          },
          {
            'module': 'a',
            'file': 'a/main.dart',
            'line': 6,
            'column': 2,
            'rule': 'equivalent',
            'value': 'Card',
            'replacement': 'DsCard',
          },
        ],
      },
    ],
  };

  test('filters team and deprecated findings while keeping module totals', () {
    final text = renderGovernance(
      bundle,
      12,
      team: 'checkout',
      rule: 'deprecated',
    );
    expect(
      text,
      contains('Usos: 2 · Depreciados: 1 · Equivalentes: 1 · Literais: 1'),
    );
    expect(text, contains('Depreciados: 1 (-1)'));
    expect(text, contains('`a/main.dart`:4:2 · `deprecated` · `Old.widget`'));
    expect(text, isNot(contains('`color`')));
    expect(text, isNot(contains('### `b`')));
    expect(renderGovernance(bundle, 12), contains('Sem time'));
    expect(
      renderGovernance(bundle, 12, team: 'missing'),
      contains('não encontrado'),
    );
  });

  test(
    'introduced findings retain full totals and report unavailable scans',
    () {
      final reports = bundle['reports'] as List;
      final first = reports[0] as Map<String, Object?>;
      final second = reports[1] as Map<String, Object?>;
      final prior = Map<String, Object?>.from(first);
      prior['findings'] = [
        {
          'module': 'a',
          'file': 'a/main.dart',
          'line': 1,
          'column': 1,
          'rule': 'color',
          'value': 'Color',
        },
      ];
      final comparison = <String, Object?>{
        'reports': [prior, second],
      };
      final text = renderGovernance(comparison, 12, introducedOnly: true);
      expect(
        text,
        contains('Usos: 2 · Depreciados: 1 · Equivalentes: 1 · Literais: 1'),
      );
      expect(text, isNot(contains('`color` · `Color`')));
      expect(text, contains('`equivalent` · `Card`'));
      expect(text, contains('`deprecated` · `Old.widget`'));
      expect(
        renderGovernance(comparison, 12, rc: 'RC1', introducedOnly: true),
        contains('relatório anterior ausente'),
      );

      prior['modules'] = [
        {
          'path': 'a',
          'team': 'checkout',
          'usages': 1,
          'candidates': 0,
          'files': 1,
        },
      ];
      final unavailable = renderGovernance(
        comparison,
        12,
        rule: 'deprecated',
        introducedOnly: true,
      );
      expect(
        unavailable,
        contains('Achados depreciados introduzidos indisponíveis'),
      );
      expect(unavailable, isNot(contains('`Old.widget`')));
    },
  );

  test('legacy reports do not imply zero deprecated or a change', () {
    final legacy = <String, Object?>{
      'reports': [
        {
          'label': 'RC1',
          'scope': '',
          'modules': [
            {'path': 'a', 'files': 1, 'usages': 0, 'candidates': 0},
          ],
          'findings': <Map<String, Object?>>[],
        },
        {
          'label': 'RC2',
          'scope': '',
          'baseLabel': 'RC1',
          'modules': [
            {
              'path': 'a',
              'files': 1,
              'usages': 0,
              'candidates': 0,
              'deprecated': 1,
              'delta': {'usages': 0, 'candidates': 0},
            },
          ],
          'findings': <Map<String, Object?>>[],
        },
      ],
    };
    expect(
      renderGovernance(legacy, 12, rc: 'RC1'),
      contains('Depreciados: não analisados'),
    );
    expect(renderGovernance(legacy, 12), contains('Depreciados: 1\n'));
  });
}
