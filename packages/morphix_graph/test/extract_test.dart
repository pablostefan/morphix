import 'dart:convert';
import 'dart:io';

import 'package:morphix_graph/morphix_graph.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fixture.dart';

const _src = 'package:ds/src';
const _barrels = ['package:ds/ds.dart', 'package:ds/src/widgets/widgets.dart'];

const _button = 'lib/src/widgets/ds_button.dart';
const _theme = 'lib/src/theme/ds_theme.dart';

void main() {
  late Graph graph;

  setUpAll(() async {
    graph = await buildFixture(copyFixture());
  });

  GraphNode node(String name, [Graph? g]) => (g ?? graph).nodes.singleWhere(
    (n) => n.name == name && n.kind != NodeKind.file,
  );

  GraphEdge? edge(String from, String to, [Graph? g]) {
    final nodes = (g ?? graph).nodes;
    String id(String name) => name == ambientThemeId
        ? name
        : nodes.singleWhere((n) => n.name == name && n.kind != 'file').id;
    final f = id(from);
    final t = id(to);
    for (final e in (g ?? graph).edges) {
      if (e.from == f && e.to == t) return e;
    }
    return null;
  }

  group('nodes', () {
    test('tokens, themes, widgets, symbols and stories get their kind', () {
      expect(node('DsSpacing').kind, NodeKind.token);
      expect(node('dsGutter').kind, NodeKind.token);
      expect(node('DsTheme').kind, NodeKind.theme);
      expect(node('DsTheme').global, isTrue);
      expect(node('buildDsTheme').kind, NodeKind.theme);
      expect(node('buildDsTheme').global, isTrue);
      expect(node('DsButton').kind, NodeKind.widget);
      expect(node('DsButton').component, 'ds_button');
      expect(node('DsBadge').component, 'badge_pro');
      expect(node('DsButtonVariant').kind, NodeKind.symbol);
      expect(node('_DsCardState').kind, NodeKind.symbol);
      expect(node('_DsCardState').component, 'ds_card');
      expect(node('dsButtonLong').kind, NodeKind.story);
      expect(node('dsButtonLong').component, 'ds_button');
    });

    test('the ambient theme node exists and is global', () {
      final theme = graph.nodesById[ambientThemeId]!;
      expect(theme.kind, NodeKind.theme);
      expect(theme.global, isTrue);
    });

    test('one file node per file, barrels included', () {
      final files = graph.nodes
          .where((n) => n.kind == NodeKind.file)
          .map((n) => n.file)
          .toSet();
      final onDisk = Directory(p.join('test', 'fixtures', 'ds', 'lib'))
          .listSync(recursive: true)
          .whereType<File>()
          .map(
            (f) => p.posix.joinAll(
              p.split(
                p.relative(f.path, from: p.join('test', 'fixtures', 'ds')),
              ),
            ),
          )
          .toSet();
      expect(files, onDisk);
      expect(files, contains('lib/ds.dart'));
      expect(files, contains('lib/src/widgets/widgets.dart'));
    });

    test('package name and resolution errors', () {
      expect(graph.package, 'ds');
      expect(graph.errors, 0);
    });
  });

  test('resolves unannotated widgets through a plain function', () async {
    final root = copyFixture();
    editFixture(root, _button, '@Morphix()', '');
    File(p.join(root, 'lib', 'consumer.dart')).writeAsStringSync('''
import 'package:flutter/material.dart';
import 'src/widgets/ds_button.dart';

Widget makeAction() => const DsButton();

class Checkout extends StatelessWidget {
  @override
  Widget build(BuildContext context) => makeAction();
}
''');
    final g = await buildFixture(root);
    expect(g.errors, 0);
    expect(edge('makeAction', 'DsButton', g), isNotNull);
    expect(edge('Checkout', 'makeAction', g), isNotNull);
    expect(node('Checkout', g).component, 'checkout');
  });

  group('barrel', () {
    test('no edge starts or ends at a barrel', () {
      for (final e in graph.edges) {
        expect(_barrels, isNot(contains(e.from)));
        expect(_barrels, isNot(contains(e.to)));
      }
    });

    test('an import through the barrel points to the declaring file', () {
      final e = edge('_DsCardState', 'DsButton')!;
      expect(e.to, '$_src/widgets/ds_button.dart#DsButton');
    });

    test('no declaration node has a barrel id', () {
      for (final n in graph.nodes.where((n) => n.kind != NodeKind.file)) {
        expect(_barrels.any(n.id.startsWith), isFalse, reason: n.id);
      }
    });
  });

  test('inheritance: DsIconButton extends DsButton', () {
    expect(edge('DsIconButton', 'DsButton')!.kind, EdgeKind.extendsKind);
  });

  test('token edges: widgets and themes reading tokens', () {
    expect(edge('DsButton', 'DsSpacing')!.kind, EdgeKind.token);
    expect(edge('DsButton', 'dsGutter')!.kind, EdgeKind.token);
    expect(edge('DsTheme', 'DsSpacing')!.kind, EdgeKind.token);
  });

  test('theme: widgets reach the theme only through the ambient node', () {
    expect(edge('DsButton', ambientThemeId)!.kind, EdgeKind.theme);
    expect(edge(ambientThemeId, 'DsTheme')!.kind, EdgeKind.theme);
    expect(edge(ambientThemeId, 'buildDsTheme')!.kind, EdgeKind.theme);
    expect(edge('DsButton', 'DsTheme'), isNull);
  });

  test('closure: a widget built inside a closure is a certain use', () {
    final e = edge('_DsCardState', 'DsButton')!;
    expect(e.kind, EdgeKind.uses);
    expect(e.uncertain, isFalse);
  });

  group('uncertain edges', () {
    test('a Type literal is uncertain', () {
      expect(edge('DsPicker', 'DsButton')!.uncertain, isTrue);
    });

    test('a certain reference wins over the @Story argument', () {
      expect(edge('dsButtonLong', 'DsButton')!.uncertain, isFalse);
    });
  });

  test('doc comment references are not dependencies', () {
    expect(edge('DsButton', 'DsCard'), isNull);
  });

  test('determinism: same input, same sorted graph', () async {
    final root = copyFixture();
    final a = await buildFixture(root);
    final b = await buildFixture(root);
    expect(jsonEncode(a.toJson()), jsonEncode(b.toJson()));
    final ids = a.nodes.map((n) => n.id).toList();
    expect(ids, [...ids]..sort());
    final keys = [
      for (final e in a.edges) [e.from, e.to, e.kind].join('\u0000'),
    ];
    expect(keys, [...keys]..sort());
  });

  group('hash', () {
    test('comments and whitespace keep the hash', () async {
      final root = copyFixture();
      editFixture(
        root,
        _button,
        'final theme = Theme.of(context);',
        '// a new comment\n    final    theme   =   Theme.of(context);',
      );
      final head = await buildFixture(root);
      expect(node('DsButton', head).hash, node('DsButton').hash);
    });

    test('changing a token read changes only the edited declaration', () async {
      final root = copyFixture();
      editFixture(root, _button, 'DsSpacing.md', 'DsSpacing.sm');
      final head = await buildFixture(root);
      expect(node('DsButton', head).hash, isNot(node('DsButton').hash));
      expect(node('DsCard', head).hash, node('DsCard').hash);
      expect(node('_DsCardState', head).hash, node('_DsCardState').hash);
      GraphNode file(String f) => graph.nodes.singleWhere(
        (n) => n.kind == NodeKind.file && n.file == f,
      );
      GraphNode headFile(String f) =>
          head.nodes.singleWhere((n) => n.kind == NodeKind.file && n.file == f);
      expect(
        headFile('lib/src/widgets/ds_card.dart').hash,
        file('lib/src/widgets/ds_card.dart').hash,
      );
    });
  });

  group('end to end with computeImpact', () {
    test(
      'a padding change reaches ds_card and the uncertain ds_picker',
      () async {
        final root = copyFixture();
        editFixture(root, _button, 'DsSpacing.md', 'DsSpacing.sm');
        final head = await buildFixture(root);
        final r = computeImpact(
          base: graph,
          head: head,
          changedFiles: [_button],
        );
        final card = r.components['ds_card']!;
        expect(card.role, ImpactRole.dependent);
        expect(card.via, ['ds_button']);
        expect(card.path.last, 'DsButton');
        expect(card.path.first, anyOf('DsCard', '_DsCardState'));
        expect(r.components['ds_picker']!.uncertain, isTrue);
        final picker = r.dependents.where((d) => d.name == 'DsPicker');
        expect(picker, isNotEmpty);
        expect(picker.every((d) => d.uncertain), isTrue);
      },
    );

    test('a theme change is a global change, not a dependent', () async {
      final root = copyFixture();
      editFixture(root, _theme, 'DsSpacing.md', 'DsSpacing.sm');
      final head = await buildFixture(root);
      final r = computeImpact(base: graph, head: head, changedFiles: [_theme]);
      expect(r.dependents, isEmpty);
      final changed = r.globals.singleWhere((g) => g.reason == 'changed');
      expect(
        changed.components,
        containsAll(['ds_button', 'ds_card', 'badge_pro']),
      );
    });
  });

  test('resolution errors are counted and the graph keeps its nodes', () async {
    final root = copyFixture();
    File(p.join(root, 'lib', 'src', 'broken.dart')).writeAsStringSync(
      "import 'package:ds/missing.dart';\n\nconst brokenValue = 1;\n",
    );
    final g = await buildFixture(root);
    expect(g.errors, 1);
    final before = graph.nodes.map((n) => n.id).toSet();
    final after = g.nodes.map((n) => n.id).toSet();
    expect(after.containsAll(before), isTrue);
    expect(after.difference(before), {
      'package:ds/src/broken.dart',
      'package:ds/src/broken.dart#brokenValue',
    });
  });

  test(
    'fixture integration graph includes component, theme and token edges',
    () async {
      final g = await buildGraph(rootDir: copyFixture());
      GraphNode n(String name) =>
          g.nodes.singleWhere((x) => x.name == name && x.kind != NodeKind.file);
      String id(String name) => name == ambientThemeId ? name : n(name).id;
      bool has(String from, String to, String kind) => g.edges.any(
        (e) => e.from == id(from) && e.to == id(to) && e.kind == kind,
      );
      expect(has('_DsCardState', 'DsButton', EdgeKind.uses), isTrue);
      expect(has('DsButton', ambientThemeId, EdgeKind.theme), isTrue);
      expect(has(ambientThemeId, 'DsTheme', EdgeKind.theme), isTrue);
      expect(has('DsButton', 'DsSpacing', EdgeKind.token), isTrue);
      expect(n('dsButtonLong').component, 'ds_button');
    },
  );
}
