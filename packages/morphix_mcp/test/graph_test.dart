import 'package:morphix_mcp/morphix_mcp.dart';
import 'package:test/test.dart';

import 'support/fake_http.dart';

GraphIndex pr12Graph() => GraphIndex.fromJson(fixtureJson('graph.json'));

/// A graph of widgets named by [ids]; [edges] are `from` depends on `to`,
/// the third entry marks the uncertain ones. [globals] are global nodes.
GraphIndex tinyGraph(
  List<String> ids,
  List<(String, String, bool)> edges, {
  Set<String> globals = const {},
}) => GraphIndex.fromJson({
  'nodes': [
    for (final id in ids)
      {
        'id': id,
        'kind': globals.contains(id) ? 'theme' : 'widget',
        'name': id,
        'global': globals.contains(id),
      },
  ],
  'edges': [
    for (final (from, to, uncertain) in edges)
      {'from': from, 'to': to, 'kind': 'uses', 'uncertain': uncertain},
  ],
});

void main() {
  group('find', () {
    final graph = pr12Graph();

    test('by name, case-insensitive name and exact id', () {
      expect(graph.find('DsSpacing')?.kind, 'token');
      expect(graph.find('dsbutton')?.name, 'DsButton');
      final id = graph.nodes.keys.firstWhere((k) => k.endsWith('#DsCard'));
      expect(graph.find(id)?.name, 'DsCard');
    });

    test('a member resolves to its declaration', () {
      expect(graph.find('DsSpacing.lg')?.name, 'DsSpacing');
      expect(graph.find('DsRadius.pill')?.name, 'DsRadius');
    });

    test('by component id', () {
      expect(graph.find('ds_card')?.name, 'DsCard');
      expect(graph.find('ds_button')?.name, 'DsButton');
    });

    test('a file node loses to the declaration', () {
      final node = graph.find('ds_card.dart');
      expect(node?.kind, 'widget');
      expect(node?.name, 'DsCard');
    });

    test('unknown and empty queries find nothing', () {
      expect(graph.find('Nope'), isNull);
      expect(graph.find('  '), isNull);
    });
  });

  group('dependents', () {
    final graph = pr12Graph();

    test('walks breadth first with depth and path', () {
      final r = graph.dependents(graph.find('DsRadius')!);
      expect(
        [for (final d in r.dependents) d.node.name],
        ['DsButton', 'DsCard'],
      );
      expect([for (final d in r.dependents) d.depth], [1, 2]);
      expect(r.dependents[0].path, ['DsButton', 'DsRadius']);
      expect(r.dependents[1].path, ['DsCard', 'DsButton', 'DsRadius']);
      expect(r.dependents.any((d) => d.uncertain), isFalse);
      expect(r.components, ['ds_button', 'ds_card']);
      expect(r.globals, isEmpty);
    });

    test('respects max depth', () {
      final r = graph.dependents(graph.find('DsRadius')!, maxDepth: 1);
      expect([for (final d in r.dependents) d.node.name], ['DsButton']);
      expect(r.maxDepth, 1);
      expect(r.truncated, isTrue);
      expect(r.directCount, 1);
      expect(r.indirectCount, 0);
    });

    test('a cycle at the limit does not imply deeper consumers', () {
      final g = tinyGraph(
        ['X', 'Y', 'Z'],
        [('Y', 'X', false), ('Z', 'Y', false), ('X', 'Z', false)],
      );
      final r = g.dependents(g.find('X')!, maxDepth: 2);
      expect(r.truncated, isFalse);
      expect(r.indirectCount, 1);
      expect(
        renderDependents(r, g, source: 'test'),
        contains('1 direto(s), 1 indireto(s)'),
      );
    });

    test('does not cross a global node and reports it', () {
      final r = graph.dependents(graph.find('DsSpacing')!);
      expect(
        [for (final d in r.dependents) d.node.name],
        ['DsBadge', 'DsCard', 'DsTheme'],
      );
      expect([for (final g in r.globals) g.name], ['Theme.of(context)']);
      final fromTheme = graph.dependents(graph.find('DsTheme')!);
      expect(fromTheme.dependents, isEmpty);
      expect([for (final g in fromTheme.globals) g.id], ['morphix:theme']);
    });

    test('never lists file nodes', () {
      final r = graph.dependents(graph.find('DsButton')!);
      expect(r.dependents.map((d) => d.node.kind), isNot(contains('file')));
    });

    test('uncertain only when there is no certain path', () {
      final g = tinyGraph(
        ['X', 'Y', 'Z', 'W', 'V'],
        [
          ('Y', 'X', true),
          ('Z', 'X', false),
          ('W', 'Y', false),
          ('V', 'X', true),
          ('V', 'Z', false),
        ],
      );
      final r = g.dependents(g.find('X')!);
      final byName = {for (final d in r.dependents) d.node.name: d};
      expect(byName['Z']?.uncertain, isFalse);
      expect(byName['Y']?.uncertain, isTrue);
      expect(byName['Y']?.depth, 1);
      expect(byName['W']?.uncertain, isTrue);
      expect(byName['W']?.path, ['W', 'Y', 'X']);
      expect(byName['V']?.uncertain, isFalse);
      expect(byName['V']?.depth, 2);
      expect(byName['V']?.path, ['V', 'Z', 'X']);
    });

    test('ignores edges to nodes that are not in the graph', () {
      final g = tinyGraph(['X'], [('Ghost', 'X', false)]);
      expect(g.dependents(g.find('X')!).dependents, isEmpty);
    });
  });

  test('globalReach lists the components that read the global node', () {
    final graph = pr12Graph();
    final theme = graph.nodes['morphix:theme']!;
    expect(graph.globalReach(theme), ['ds_badge', 'ds_button']);
  });

  test('suggest returns close names without file nodes', () {
    final graph = pr12Graph();
    expect(graph.suggest('dsb'), unorderedEquals(['DsButton', 'DsBadge']));
    expect(graph.suggest('spacing'), ['DsSpacing']);
    expect(graph.suggest('ds', max: 3), hasLength(3));
    expect(graph.suggest('ds_card.dart'), isEmpty);
    expect(graph.suggest('zzz'), isEmpty);
  });

  test('filesOf and sha', () {
    final graph = pr12Graph();
    expect(graph.filesOf('ds_card'), ['lib/src/widgets/ds_card.dart']);
    expect(graph.sha, startsWith('abcdef'));
  });

  test(
    'reads optional deprecated usages and analysis completeness metadata',
    () {
      final graph = GraphIndex.fromJson({
        'schemaVersion': 1,
        'deprecatedUsages': [
          {
            'from': 'callsite',
            'to': 'old-api',
            'symbol': 'OldButton',
            'package': 'design_system',
            'module': 'widgets/buttons',
            'file': 'lib/buttons.dart',
            'line': 8,
            'column': 4,
            'introduced': true,
          },
        ],
        'analyzedPackages': ['design_system'],
        'skippedPackages': [],
        'errors': 0,
      });
      expect(graph.hasDeprecatedUsages, isTrue);
      expect(graph.deprecatedUsages.single.symbol, 'OldButton');
      expect(graph.deprecatedUsages.single.introduced, isTrue);
      expect(graph.analyzedPackages, ['design_system']);
      expect(graph.skippedPackages, isEmpty);
      expect(graph.errors, 0);
    },
  );

  test('accepts graph v1 without optional deprecated usage fields', () {
    final graph = GraphIndex.fromJson({'schemaVersion': 1});
    expect(graph.hasDeprecatedUsages, isFalse);
    expect(graph.deprecatedUsages, isEmpty);
  });

  test(
    'defaults introduced to false when deprecated usage predates metadata',
    () {
      final graph = GraphIndex.fromJson({
        'schemaVersion': 1,
        'deprecatedUsages': [
          {
            'from': 'callsite',
            'to': 'old-api',
            'symbol': 'OldButton',
            'package': 'design_system',
            'module': 'buttons',
            'file': 'lib/button.dart',
            'line': 1,
            'column': 1,
          },
        ],
      });
      expect(graph.hasDeprecatedUsages, isTrue);
      expect(graph.deprecatedUsages.single.introduced, isFalse);
    },
  );

  test('rejects malformed deprecated usage entries', () {
    expect(
      () => GraphIndex.fromJson({
        'deprecatedUsages': [{}],
      }),
      throwsFormatException,
    );
    expect(
      () => GraphIndex.fromJson({'deprecatedUsages': 'invalid'}),
      throwsFormatException,
    );
  });
}
