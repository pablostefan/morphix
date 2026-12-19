import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/capture/flow_html.dart';
import 'package:morphix/src/capture/flow_map.dart';

const source = '''
schemaVersion: 1
id: journey
title: "A <journey>"
order: [start, retry, done]
steps:
  start:
    title: Start
    screen: pkg/page/start
    actions:
      next: {label: Continue, to: retry}
  retry:
    title: Retry
    screen: pkg/page/retry
    actions:
      again: {label: Again, to: retry}
      finish: {label: Finish, to: done}
  done:
    title: Done
    screen: pkg/page/done
    end: true
''';
void main() {
  test('parses a cycle with an exit and serializes the graph', () {
    final flow = parseFlowMap(source);
    expect(flow.order, ['start', 'retry', 'done']);
    expect(flow.steps['retry']!.actions['again']!.to, 'retry');
    expect(flow.toJson()['schemaVersion'], 1);
  });
  test('rejects duplicates, invalid graphs and unsupported syntax', () {
    for (final invalid in [
      source.replaceFirst('id: journey', 'id: journey\nid: other'),
      source.replaceFirst('{label: Continue, to: retry}',
          '{label: Continue, to: retry, to: done}'),
      source.replaceFirst('to: done', 'to: missing'),
      source
          .replaceFirst('to: retry', 'to: done')
          .replaceFirst('to: retry}', 'to: done}'),
      source.replaceFirst('end: true', 'end: "true"'),
      source.replaceFirst('schemaVersion: 1', 'schemaVersion: "1"'),
      source.replaceFirst('end: true', 'end: false'),
      source.replaceFirst('pkg/page/start', '../page/start'),
      source.replaceFirst('to: done', 'to: retry'),
      source.replaceFirst('[start, retry, done]', '[start, retry, retry]'),
      source.replaceFirst(
          'end: true', 'end: true\n    actions: {bad: {label: X, to: start}}'),
      '$source\ninvalid line',
    ]) {
      expect(() => parseFlowMap(invalid), throwsFormatException);
    }
  });
  test('discovers recursively and rejects duplicate IDs and links', () {
    final root = Directory.systemTemp.createTempSync('flow-map-test');
    addTearDown(() => root.deleteSync(recursive: true));
    final dir = Directory('${root.path}/flows/domain')
      ..createSync(recursive: true);
    File('${dir.path}/a.flow.yaml').writeAsStringSync(source);
    expect(loadFlowMaps(root).keys, ['journey']);
    File('${dir.path}/b.flow.yaml').writeAsStringSync(source);
    expect(() => loadFlowMaps(root), throwsFormatException);
    File('${dir.path}/b.flow.yaml').deleteSync();
    Link('${dir.path}/link').createSync(root.path);
    expect(() => loadFlowMaps(root), throwsFormatException);
  });
  test('renders escaped offline HTML and safe image references', () {
    final flow = parseFlowMap(source);
    final capture = <String, dynamic>{
      'status': 'captured',
      'file': 'images/${'a' * 64}.png',
      'commit': '<script>',
      'profile': 'test',
      'origin': 'local',
      'simulation': true
    };
    final html = renderFlowHtml(flow, {'pkg/page/start': capture});
    expect(html, contains('&lt;journey&gt;'));
    expect(html, contains('&lt;script&gt;'));
    expect(html, contains('href="#retry"'));
    expect(html, contains('Pendente'));
    expect(html, contains('não executam'));
    capture['file'] = '../secret.png';
    expect(() => renderFlowHtml(flow, {'pkg/page/start': capture}),
        throwsFormatException);
  });
}
