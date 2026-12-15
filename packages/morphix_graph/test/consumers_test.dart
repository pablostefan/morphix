import 'dart:convert';
import 'dart:io';

import 'package:morphix_graph/morphix_graph.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/fixture.dart';

void main() {
  late String root, workspace;
  setUp(() {
    root = copyFixture();
    workspace = p.dirname(root);
    File('$root/lib/legacy.dart').writeAsStringSync("""
@Deprecated('Use Modern')
class Legacy {}
class Modern {
  Modern();
  @deprecated Modern.old();
  @deprecated final int value = 0;
  @Deprecated('Use next') void previous() {}
}
""");
    File('$workspace/app/lib/page.dart').writeAsStringSync("""
import 'package:ds/legacy.dart' as ds;
import 'package:flutter/widgets.dart';
class Page extends Widget {
  void render() {
    ds.Legacy();
    final item = ds.Modern.old();
    print(item.value);
    item.previous();
    Legacy(); // ds.Legacy()
    print('ds.Legacy()');
  }
}
class Legacy {}
""");
  });

  void config({bool shared = false, String ds = 'ds'}) {
    final folder = shared ? workspace : '$workspace/app';
    final file = File('$folder/.dart_tool/package_config.json')
      ..createSync(recursive: true);
    if (shared) File('$root/.dart_tool/package_config.json').deleteSync();
    file.writeAsStringSync(
      jsonEncode({
        'configVersion': 2,
        'packages': [
          for (final entry in {
            'app': 'app',
            'ds': ds,
            'flutter': 'flutter_stub',
            'morphix_annotations': 'annotations_stub',
          }.entries)
            {
              'name': entry.key,
              'rootUri': Directory('$workspace/${entry.value}').uri.toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.11',
            },
        ],
      }),
    );
  }

  Future<Graph> scan(List<String> consumers) =>
      buildGraph(rootDir: root, workspaceRoot: workspace, consumers: consumers);

  test(
    'governance counts resolved DS references only in covered modules',
    () async {
      config();
      final out = File('$workspace/report.json');
      Future<int> run(bool includeConsumer) => runCli([
        'governance',
        '--root',
        workspace,
        '--package-root',
        root,
        if (includeConsumer) ...['--consumer', 'app'],
        '--policy',
        jsonEncode({
          'paths': ['app/lib'],
          'teams': {'app/lib': 'Checkout'},
          'components': ['Modern'],
          'deprecated': true,
        }),
        '--out',
        out.path,
      ]);
      expect(await run(false), isNot(exitOk));
      expect(out.existsSync(), isFalse);
      expect(await run(true), exitOk);
      final report = jsonDecode(out.readAsStringSync());
      expect(report['modules'].single['team'], 'Checkout');
      expect(report['modules'].single['deprecated'], 4);
      expect(
        (report['findings'] as List)
            .where((f) => f['rule'] == 'deprecated')
            .map((f) => f['value']),
        ['Legacy', 'Modern.old', 'Modern.value', 'Modern.previous'],
      );
    },
  );

  for (final shared in [false, true]) {
    test(
      'resolved locations across packages, shared config: $shared',
      () async {
        config(shared: shared);
        final graph = await scan(['app', 'app']);
        final usages = graph.deprecatedUsages!;
        expect(usages.map((u) => u['symbol']), [
          'Legacy',
          'Modern.old',
          'Modern.value',
          'Modern.previous',
        ]);
        expect(usages.map((u) => u['line']), [5, 6, 7, 8]);
        expect(usages.first, containsPair('column', 8));
        for (final u in usages) {
          expect(u['module'], 'app');
          expect(u['package'], 'app');
          expect(u['file'], 'app/lib/page.dart');
          expect(u['from'], 'package:app/page.dart#Page');
          expect(
            graph.edges.any(
              (edge) => edge.from == u['from'] && edge.to == u['to'],
            ),
            isTrue,
          );
        }
        final page = graph.nodesById['package:app/page.dart#Page']!;
        expect(page.kind, NodeKind.widget);
        expect(page.component, isNull);
        expect(page.file, '../app/lib/page.dart');
        expect(graph.errors, 0);
        expect(graph.analyzedPackages, ['app', 'ds']);
        expect(Graph.fromJson(graph.toJson()).toJson(), graph.toJson());
      },
    );
  }
  test('missing packages or unresolved consumers are visible', () async {
    final graph = await scan(['app', 'missing']);
    expect(graph.skippedPackages, ['app', 'missing']);
    expect(graph.analyzedPackages, ['ds']);
    expect(graph.deprecatedUsages, isEmpty);
    expect(Graph.fromJson({'schemaVersion': 1}).deprecatedUsages, isNull);
  });
  test('another copy with the same package URI is not the local DS', () async {
    Directory('$workspace/cached/lib').createSync(recursive: true);
    File('$root/lib/legacy.dart').copySync('$workspace/cached/lib/legacy.dart');
    config(ds: 'cached');
    final graph = await scan(['app']);
    expect(graph.deprecatedUsages, isEmpty);
    expect(graph.errors, greaterThan(0));
    expect(
      graph.edges.where(
        (e) =>
            e.from.startsWith('package:app/') && e.to.startsWith('package:ds/'),
      ),
      isEmpty,
    );
  });
  test('workspace boundary', () async {
    Link('$workspace/escape').createSync(p.dirname(workspace));
    for (final path in ['../app', workspace, 'escape']) {
      await expectLater(scan([path]), throwsA(isA<GraphInputException>()));
    }
  });
}
