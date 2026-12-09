import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:morphix_graph/morphix_graph.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// Copies the `app` fixture (and the `morphix` stub) to a temp dir with a
/// hand-written package_config; returns the path of `app/`.
String _copyApp() {
  final tmp = Directory.systemTemp.createTempSync('morphix_mocks_fixture_');
  addTearDown(() => tmp.deleteSync(recursive: true));
  for (final name in const ['app', 'morphix_stub']) {
    _copy(
      Directory(p.join('test', 'fixtures', name)),
      Directory(p.join(tmp.path, name))..createSync(),
    );
  }
  final root = p.join(tmp.path, 'app');
  Directory(p.join(root, '.dart_tool')).createSync(recursive: true);
  File(p.join(root, '.dart_tool', 'package_config.json')).writeAsStringSync(
    jsonEncode({
      'configVersion': 2,
      'packages': [
        for (final (name, uri) in const [
          ('app', '../'),
          ('morphix', '../../morphix_stub/'),
        ])
          {
            'name': name,
            'rootUri': uri,
            'packageUri': 'lib/',
            'languageVersion': '3.11',
          },
      ],
    }),
  );
  return root;
}

void _copy(Directory from, Directory to) {
  for (final e in from.listSync()) {
    final target = p.join(to.path, p.basename(e.path));
    if (e is Directory) {
      Directory(target).createSync();
      _copy(e, Directory(target));
    } else if (e is File) {
      e.copySync(target);
    }
  }
}

void main() {
  test('writes a fake per scenario that compiles', () async {
    final root = _copyApp();
    final result = await generateMocks(rootDir: root, types: ['CartApi']);

    expect(result.generated, ['CartApi']);
    expect(result.missing, isEmpty);
    expect(
      result.unsupported,
      containsAll(['CartApi.label', 'CartApi.generic']),
    );

    final src = result.source;
    expect(src, contains("import 'package:app/api.dart';"));
    expect(src, contains('class MorphixFakeCartApi implements CartApi'));
    // Inherited getter is implemented too.
    expect(src, contains('String get auditId'));
    // Futures: ok has items, empty has none, error fails, loading never ends.
    expect(
      src,
      contains('Future<List<Item>> items(String cartId, {int limit = 20})'),
    );
    expect(src, contains('Completer<List<Item>>().future'));
    expect(src, contains('<Item>[]'));
    expect(src, contains('Future<void> clear()'));
    expect(src, contains('Stream<int>.empty()'));
    // Models are built from their constructor with required arguments.
    expect(
      src,
      contains(
        "Item(id: 'Exemplo', title: 'Exemplo', price: Money(1, currency: Currency.brl))",
      ),
    );
    expect(src, contains('MorphixScenario.empty => null'));
    expect(
      src,
      contains('CartApi: (scenario) => MorphixFakeCartApi(scenario),'),
    );

    // The generated file is valid Dart against the fixture.
    File(p.join(root, 'lib', 'morphix_mocks.g.dart')).writeAsStringSync(src);
    final collection = AnalysisContextCollection(
      includedPaths: [p.join(root, 'lib')],
    );
    try {
      final file = p.join(root, 'lib', 'morphix_mocks.g.dart');
      final unit = await collection
          .contextFor(file)
          .currentSession
          .getResolvedUnit(file);
      expect(unit, isA<ResolvedUnitResult>());
      final errors = (unit as ResolvedUnitResult).diagnostics
          .where((d) => d.severity == Severity.error)
          .map((d) => '${d.message} @${d.offset}')
          .toList();
      expect(errors, isEmpty, reason: src);
    } finally {
      await collection.dispose();
    }
  });

  test('reports names that no class has', () async {
    final result = await generateMocks(
      rootDir: _copyApp(),
      types: ['CartApi', 'Nope'],
    );
    expect(result.missing, ['Nope']);
    expect(result.generated, ['CartApi']);
  });

  test('the cli writes the file and fails on a missing type', () async {
    final root = _copyApp();
    final out = p.join(root, 'out', 'mocks.g.dart');
    final ok = await runCli([
      'mocks',
      '--root',
      root,
      '--type',
      'CartApi',
      '--out',
      out,
    ]);
    expect(ok, exitOk);
    expect(File(out).readAsStringSync(), contains('MorphixFakeCartApi'));
    final bad = await runCli(['mocks', '--root', root, '--type', 'Nope']);
    expect(bad, exitInput);
    final usage = await runCli(['mocks', '--root', root]);
    expect(usage, exitUsage);
  });
}
