import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:morphix_graph/morphix_graph.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// An [IOSink] that keeps what was written.
class _Capture {
  _Capture() {
    _controller.stream.listen(_bytes.addAll, onDone: _done.complete);
  }

  final _controller = StreamController<List<int>>();
  final _bytes = <int>[];
  final _done = Completer<void>();
  late final IOSink sink = IOSink(_controller.sink);

  /// Closes the sink and returns everything written to it.
  Future<String> text() async {
    await sink.close();
    await _done.future;
    return utf8.decode(_bytes);
  }
}

const _button = 'package:ds/src/widgets/ds_button.dart#DsButton';
const _card = 'package:ds/src/widgets/ds_card.dart#DsCard';

Graph _graph(String buttonHash) => Graph(
  sha: 'abc',
  package: 'ds',
  nodes: [
    GraphNode(
      id: _button,
      kind: NodeKind.widget,
      name: 'DsButton',
      file: 'lib/src/widgets/ds_button.dart',
      component: 'ds_button',
      hash: buttonHash,
    ),
    const GraphNode(
      id: _card,
      kind: NodeKind.widget,
      name: 'DsCard',
      file: 'lib/src/widgets/ds_card.dart',
      component: 'ds_card',
      hash: 'c0',
    ),
  ],
  edges: const [GraphEdge(from: _card, to: _button, kind: EdgeKind.uses)],
);

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('morphix_graph_cli'));
  tearDown(() => tmp.deleteSync(recursive: true));

  String write(String name, Object json) {
    final f = File(p.join(tmp.path, name))..writeAsStringSync(jsonEncode(json));
    return f.path;
  }

  Future<(int, String, String)> run(List<String> args) async {
    final out = _Capture();
    final err = _Capture();
    final code = await runCli(args, out: out.sink, err: err.sink);
    return (code, await out.text(), await err.text());
  }

  test('no arguments prints usage and exits 64', () async {
    final (code, _, err) = await run([]);
    expect(code, exitUsage);
    expect(err, contains('morphix_graph build'));
  });

  test('--help exits 0', () async {
    final (code, _, _) = await run(['--help']);
    expect(code, exitOk);
  });

  test('unknown command and missing options exit 64', () async {
    expect((await run(['graph'])).$1, exitUsage);
    expect((await run(['build'])).$1, exitUsage);
    expect((await run(['impact'])).$1, exitUsage);
    expect((await run(['build', '--nope'])).$1, exitUsage);
    final head = write('head.json', _graph('b0').toJson());
    expect(
      (await run(['impact', '--head', head, '--max-depth', '0'])).$1,
      exitUsage,
    );
  });

  test('build without pubspec or package_config exits 65', () async {
    final (code, _, err) = await run(['build', '--root', tmp.path]);
    expect(code, exitInput);
    expect(err, contains('pubspec.yaml'));

    File(p.join(tmp.path, 'pubspec.yaml')).writeAsStringSync('name: ds\n');
    final (code2, _, err2) = await run(['build', '--root', tmp.path]);
    expect(code2, exitInput);
    expect(err2, contains('package_config.json'));
  });

  test('impact with a missing or invalid graph exits 65', () async {
    final missing = p.join(tmp.path, 'none.json');
    expect((await run(['impact', '--head', missing])).$1, exitInput);
    final bad = write('bad.json', {'schemaVersion': 2});
    expect((await run(['impact', '--head', bad])).$1, exitInput);
    final list = write('list.json', [1, 2]);
    expect((await run(['impact', '--head', list])).$1, exitInput);
  });

  test('impact reads Base, Head and changed files and writes --out', () async {
    final base = write('base.json', _graph('b0').toJson());
    final head = write('head.json', _graph('b1').toJson());
    final changed = File(p.join(tmp.path, 'changed.txt'))
      ..writeAsStringSync('lib/src/widgets/ds_button.dart\n\n');
    final outPath = p.join(tmp.path, 'out', 'impact.json');
    final (code, stdoutText, _) = await run([
      'impact',
      '--base',
      base,
      '--head',
      head,
      '--changed-from',
      changed.path,
      '--max-depth',
      '2',
      '--out',
      outPath,
    ]);
    expect(code, exitOk);
    expect(stdoutText, isEmpty);
    final json = jsonDecode(File(outPath).readAsStringSync()) as Map;
    expect(json['schemaVersion'], graphSchemaVersion);
    expect(json['baseAvailable'], isTrue);
    expect(json['maxDepth'], 2);
    final components = json['components'] as Map;
    expect((components['ds_button'] as Map)['role'], ImpactRole.changed);
    expect(components['ds_card'], {
      'role': ImpactRole.dependent,
      'via': ['ds_button'],
      'path': ['DsCard', 'DsButton'],
      'depth': 1,
    });
  });

  test('impact without --base or changed files writes to stdout', () async {
    final head = write('head.json', _graph('b1').toJson());
    final (code, stdoutText, _) = await run(['impact', '--head', head]);
    expect(code, exitOk);
    final json = jsonDecode(stdoutText) as Map;
    expect(json['baseAvailable'], isFalse);
    expect(json['changed'], isEmpty);
  });

  test('readGraph round trips graph.json', () async {
    final path = write('g.json', _graph('b0').toJson());
    final g = await readGraph(path);
    expect(g.toJson(), _graph('b0').toJson());
    expect(g.nodesById.keys, containsAll([_button, _card]));
  });
}
