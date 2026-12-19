import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/capture/capture_command.dart';

void main() {
  late Directory root;
  late Directory source;
  late Map<String, dynamic> record;
  late Map<String, dynamic> index;
  const screen = 'pkg/page/ready';
  setUp(() {
    root = Directory.systemTemp.createTempSync('brand-test-');
    source = Directory('${root.path}/source')..createSync();
    final flow = File('${root.path}/flows/test.flow.yaml')
      ..createSync(recursive: true);
    flow.writeAsStringSync('''
schemaVersion: 1
id: test
title: Test
order: [review]
steps:
  review:
    title: Review
    screen: pkg/page/ready
    end: true
''');
    final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');
    final hash = sha256.convert(bytes).toString();
    final image = File('${source.path}/images/$hash.png')
      ..createSync(recursive: true);
    image.writeAsBytesSync(bytes);
    record = {
      'screen': screen,
      'brand': 'indigo',
      'resourceId': 'indigo_v1',
      'origin': 'flutter_test',
      'status': 'captured',
      'commit': 'abc',
      'engine': 'abc',
      'run': 'run',
      'flutter': '3.50.2',
      'simulation': false,
      'scenario': 'demo',
      'profile': 'phone',
      'locale': 'pt-BR',
      'theme': 'light',
      'font': 'Demo',
      'width': 1,
      'height': 1,
      'dpr': 1,
      'textScale': 1,
      'safeArea': [0, 0, 0, 0],
      'elapsedMs': 1,
      'peakRss': 1,
      'file': 'images/$hash.png',
      'sha256': hash,
    };
    index = {
      'schemaVersion': 1,
      'mode': 'capture',
      'brand': 'indigo',
      'resourceId': 'indigo_v1',
      'requestedBrand': 'indigo',
      'captures': {screen: record}
    };
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<int> reuse([String? brand]) {
    File('${source.path}/index.json').writeAsStringSync(jsonEncode(index));
    return runCaptureCommand('map', [
      '--dir',
      root.path,
      '--flow',
      'test',
      '--from',
      source.path,
      if (brand != null) ...['--brand', brand]
    ]);
  }

  test('retains the resolved brand and resource on reuse', () async {
    expect(await reuse('indigo'), 0);
    final out = Directory('${root.path}/.morphix/captures').listSync().single;
    final result =
        jsonDecode(File('${out.path}/index.json').readAsStringSync());
    expect(result['brand'], 'indigo');
    expect(result['captures'][screen]['resourceId'], 'indigo_v1');
    expect(File('${out.path}/index.html').readAsStringSync(),
        contains('indigo_v1'));
  });
  test('prevents relabelling a capture or mixing resources', () async {
    expect(await reuse('jade'), 64);
    record['resourceId'] = 'jade_v1';
    expect(await reuse(), 64);
    record['resourceId'] = 'indigo_v1';
    record['brand'] = 'jade';
    expect(await reuse(), 64);
    expect(
        root
            .listSync(recursive: true)
            .where((e) => e.path.endsWith('index.html')),
        isEmpty);
  });
  test('unbranded legacy data cannot satisfy a brand request', () async {
    index
      ..remove('requestedBrand')
      ..remove('brand')
      ..remove('resourceId');
    record
      ..remove('brand')
      ..remove('resourceId');
    expect(await reuse(), 0);
    expect(await reuse('indigo'), 64);
  });
}
