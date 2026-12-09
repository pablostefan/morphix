import 'package:morphix_graph/morphix_graph.dart';
import 'package:test/test.dart';

const _lib = 'package:ds/src';

String _id(String name) => '$_lib/${_file(name)}#$name';

String _file(String name) => switch (name) {
  'DsSpacing' => 'tokens/ds_spacing.dart',
  'DsRadius' => 'tokens/ds_radius.dart',
  'DsTheme' => 'theme/ds_theme.dart',
  'DsBrand' => 'theme/ds_brand.dart',
  'DsButton' || 'DsButtonVariant' => 'widgets/ds_button.dart',
  'DsCard' => 'widgets/ds_card.dart',
  'DsBadge' => 'widgets/ds_badge.dart',
  'DsPage' => 'widgets/ds_page.dart',
  'DsShell' => 'widgets/ds_shell.dart',
  'DsPicker' => 'widgets/ds_picker.dart',
  _ => 'misc/${name.toLowerCase()}.dart',
};

GraphNode _node(
  String name,
  String kind, {
  String hash = 'h0',
  String? component,
  bool global = false,
}) => GraphNode(
  id: _id(name),
  kind: kind,
  name: name,
  file: 'lib/src/${_file(name)}',
  component: component,
  hash: hash,
  global: global,
);

GraphEdge _edge(
  String from,
  String to, [
  String kind = EdgeKind.uses,
  bool uncertain = false,
]) => GraphEdge(
  from: from == ambientThemeId ? from : _id(from),
  to: to == ambientThemeId ? to : _id(to),
  kind: kind,
  uncertain: uncertain,
);

/// The design system of `morphix_design_system/` (G0 oracle) plus a page
/// three levels above the token and a picker that only names DsButton as a
/// `Type`.
Graph _ds({Map<String, String> hashes = const {}, bool withBadge = true}) {
  String h(String name) => hashes[name] ?? 'h0';
  return Graph(
    nodes: [
      _node('DsSpacing', NodeKind.token, hash: h('DsSpacing')),
      _node('DsRadius', NodeKind.token, hash: h('DsRadius')),
      _node('DsTheme', NodeKind.theme, hash: h('DsTheme'), global: true),
      _node(
        'DsButton',
        NodeKind.widget,
        hash: h('DsButton'),
        component: 'ds_button',
      ),
      _node('DsButtonVariant', NodeKind.symbol, hash: h('DsButtonVariant')),
      _node('DsCard', NodeKind.widget, hash: h('DsCard'), component: 'ds_card'),
      if (withBadge)
        _node(
          'DsBadge',
          NodeKind.widget,
          hash: h('DsBadge'),
          component: 'ds_badge',
        ),
      _node('DsPage', NodeKind.widget, hash: h('DsPage'), component: 'ds_page'),
      _node(
        'DsShell',
        NodeKind.widget,
        hash: h('DsShell'),
        component: 'ds_shell',
      ),
      _node(
        'DsPicker',
        NodeKind.widget,
        hash: h('DsPicker'),
        component: 'ds_picker',
      ),
      const GraphNode(
        id: ambientThemeId,
        kind: NodeKind.theme,
        name: 'Theme.of(context)',
        global: true,
      ),
    ],
    edges: [
      _edge(ambientThemeId, 'DsTheme', EdgeKind.theme),
      _edge('DsTheme', 'DsSpacing', EdgeKind.token),
      _edge('DsTheme', 'DsRadius', EdgeKind.token),
      _edge('DsButton', 'DsSpacing', EdgeKind.token),
      _edge('DsButton', 'DsButtonVariant'),
      _edge('DsButton', ambientThemeId, EdgeKind.theme),
      _edge('DsCard', 'DsSpacing', EdgeKind.token),
      _edge('DsCard', 'DsButton'),
      _edge('DsCard', ambientThemeId, EdgeKind.theme),
      if (withBadge) _edge('DsBadge', ambientThemeId, EdgeKind.theme),
      _edge('DsPage', 'DsCard'),
      _edge('DsShell', 'DsPage'),
      _edge('DsPicker', 'DsButton', EdgeKind.uses, true),
    ],
  );
}

void main() {
  group('computeImpact with a Base graph', () {
    test('DsButton changed: DsCard is a dependent via ds_button', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(hashes: {'DsButton': 'h1'}),
        changedFiles: ['lib/src/widgets/ds_button.dart'],
      );
      expect(r.baseAvailable, isTrue);
      expect(r.changed.map((c) => c.name), ['DsButton']);
      expect(r.changed.single.change, ChangeKind.modified);
      expect(r.globals, isEmpty);
      final card = r.components['ds_card']!;
      expect(card.role, ImpactRole.dependent);
      expect(card.via, ['ds_button']);
      expect(card.path, ['DsCard', 'DsButton']);
      expect(card.depth, 1);
      expect(r.components['ds_button']!.role, ImpactRole.changed);
      expect(r.components['ds_page']!.depth, 2);
      expect(r.components['ds_shell']!.depth, 3);
      expect(r.components.containsKey('ds_badge'), isFalse);
    });

    test('a file in the PR whose declarations kept their hash changes '
        'nothing (comment-only edit)', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(),
        changedFiles: ['lib/src/widgets/ds_card.dart'],
      );
      expect(r.changed, isEmpty);
      expect(r.dependents, isEmpty);
      expect(r.components, isEmpty);
    });

    test('changedFiles limits the hash diff to the files of the PR', () {
      // The published Base is ahead of the merge base: DsBadge differs but
      // the PR did not touch it.
      final r = computeImpact(
        base: _ds(hashes: {'DsBadge': 'other'}),
        head: _ds(hashes: {'DsButton': 'h1'}),
        changedFiles: ['./lib/src/widgets/ds_button.dart'],
      );
      expect(r.changed.map((c) => c.name), ['DsButton']);
    });

    test('without changedFiles every hash difference counts', () {
      final r = computeImpact(
        base: _ds(hashes: {'DsBadge': 'other'}),
        head: _ds(hashes: {'DsButton': 'h1'}),
      );
      expect(r.changed.map((c) => c.name), ['DsBadge', 'DsButton']);
    });

    test('max_depth cuts transitive dependents', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(hashes: {'DsButton': 'h1'}),
        changedFiles: ['lib/src/widgets/ds_button.dart'],
        maxDepth: 1,
      );
      expect(r.components.keys, containsAll(['ds_button', 'ds_card']));
      expect(r.components.containsKey('ds_page'), isFalse);
      expect(r.maxDepth, 1);
    });

    test('a widget only named as a Type is an uncertain dependent', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(hashes: {'DsButton': 'h1'}),
        changedFiles: ['lib/src/widgets/ds_button.dart'],
      );
      final picker = r.components['ds_picker']!;
      expect(picker.role, ImpactRole.dependent);
      expect(picker.uncertain, isTrue);
      expect(r.components['ds_card']!.uncertain, isFalse);
    });

    test('theme changed: one global entry, no dependent list', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(hashes: {'DsTheme': 'h1'}),
        changedFiles: ['lib/src/theme/ds_theme.dart'],
      );
      expect(r.dependents, isEmpty);
      expect(r.globals, hasLength(1));
      final g = r.globals.single;
      expect(g.name, 'DsTheme');
      expect(g.reason, 'changed');
      expect(g.components, [
        'ds_badge',
        'ds_button',
        'ds_card',
        'ds_page',
        'ds_picker',
        'ds_shell',
      ]);
      expect(r.components['ds_badge']!.role, ImpactRole.global);
      expect(r.components['ds_badge']!.via, ['DsTheme']);
      expect(g.feeders, isEmpty);
      expect(g.toJson().containsKey('feeders'), isFalse);
    });

    test('theme and the tokens it reads changed: the global keeps its '
        'reason and names the tokens that feed it', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(
          hashes: {
            'DsTheme': 'h1',
            'DsRadius': 'h1',
            'DsSpacing': 'h1',
            'DsButton': 'h1',
          },
        ),
        changedFiles: [
          'lib/src/theme/ds_theme.dart',
          'lib/src/tokens/ds_radius.dart',
          'lib/src/tokens/ds_spacing.dart',
          'lib/src/widgets/ds_button.dart',
        ],
      );
      final g = r.globals.single;
      expect(g.name, 'DsTheme');
      expect(g.reason, 'changed');
      expect(g.path, ['DsTheme']);
      expect(g.feeders, ['DsRadius', 'DsSpacing']);
      expect(g.toJson()['feeders'], ['DsRadius', 'DsSpacing']);
      expect(r.components['ds_badge']!.role, ImpactRole.global);
      expect(r.components['ds_button']!.role, ImpactRole.changed);
      final card = r.components['ds_card']!;
      expect(card.role, ImpactRole.dependent);
      expect(card.via, ['DsSpacing', 'ds_button']);
    });

    test('token changed: direct readers are dependents and the theme that '
        'reads it is a global hit, not expanded', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(hashes: {'DsSpacing': 'h1'}),
        changedFiles: ['lib/src/tokens/ds_spacing.dart'],
      );
      expect(r.components['ds_button']!.role, ImpactRole.dependent);
      expect(r.components['ds_button']!.via, ['DsSpacing']);
      expect(r.components['ds_card']!.path, ['DsCard', 'DsSpacing']);
      expect(r.components['ds_badge']!.role, ImpactRole.global);
      expect(r.globals.single.name, 'DsTheme');
      expect(r.globals.single.reason, 'dependent');
      expect(r.globals.single.path, ['DsTheme', 'DsSpacing']);
      expect(r.globals.single.feeders, ['DsSpacing']);
      // The ambient theme node is never a dependent.
      expect(r.dependents.map((d) => d.id), isNot(contains(ambientThemeId)));
    });

    test('names in globals are treated as global nodes', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(hashes: {'DsButton': 'h1'}),
        changedFiles: ['lib/src/widgets/ds_button.dart'],
        globals: ['DsButton'],
      );
      expect(r.dependents, isEmpty);
      expect(r.globals.single.name, 'DsButton');
      expect(r.components['ds_button']!.role, ImpactRole.changed);
      expect(r.components['ds_card']!.role, ImpactRole.global);
    });

    test('via lists every changed component that reaches a dependent', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(hashes: {'DsButton': 'h1', 'DsSpacing': 'h1'}),
        changedFiles: [
          'lib/src/widgets/ds_button.dart',
          'lib/src/tokens/ds_spacing.dart',
        ],
      );
      expect(r.components['ds_button']!.role, ImpactRole.changed);
      final card = r.components['ds_card']!;
      expect(card.via, ['DsSpacing', 'ds_button']);
      expect(card.depth, 1);
    });

    test('added and removed declarations', () {
      final r = computeImpact(
        base: _ds(),
        head: _ds(withBadge: false),
        changedFiles: ['lib/src/widgets/ds_badge.dart'],
      );
      expect(r.changed.single.name, 'DsBadge');
      expect(r.changed.single.change, ChangeKind.removed);
      expect(r.components['ds_badge']!.role, ImpactRole.changed);

      final added = computeImpact(
        base: _ds(withBadge: false),
        head: _ds(),
        changedFiles: ['lib/src/widgets/ds_badge.dart'],
      );
      expect(added.changed.single.change, ChangeKind.added);
    });
  });

  group('computeImpact without a Base graph (MX-802)', () {
    test('every declaration of a changed file is changed', () {
      final r = computeImpact(
        head: _ds(),
        changedFiles: ['lib/src/widgets/ds_button.dart'],
      );
      expect(r.baseAvailable, isFalse);
      expect(r.changed.map((c) => c.name), ['DsButton', 'DsButtonVariant']);
      expect(r.changed.every((c) => c.change == ChangeKind.file), isTrue);
      expect(r.components['ds_card']!.via, ['ds_button']);
    });

    test('no changed files, no Base: nothing changed', () {
      final r = computeImpact(head: _ds());
      expect(r.changed, isEmpty);
      expect(r.components, isEmpty);
    });
  });

  test('ImpactResult.toJson has the documented keys', () {
    final json = computeImpact(
      base: _ds(),
      head: _ds(hashes: {'DsButton': 'h1'}),
      changedFiles: ['lib/src/widgets/ds_button.dart'],
    ).toJson();
    expect(json.keys, [
      'schemaVersion',
      'baseAvailable',
      'maxDepth',
      'changed',
      'dependents',
      'globals',
      'components',
    ]);
    final card = (json['components'] as Map)['ds_card'] as Map;
    expect(card, {
      'role': 'dependent',
      'via': ['ds_button'],
      'path': ['DsCard', 'DsButton'],
      'depth': 1,
    });
  });

  test('Graph JSON round trip and schemaVersion check', () {
    final g = _ds();
    final back = Graph.fromJson(g.toJson());
    expect(back.toJson(), g.toJson());
    expect(
      () => Graph.fromJson({'schemaVersion': 2, 'nodes': [], 'edges': []}),
      throwsFormatException,
    );
  });
}
