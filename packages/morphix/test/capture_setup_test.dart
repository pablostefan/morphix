import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/capture/capture_command.dart';
import 'package:morphix/src/capture/capture_setup.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('capture-setup-'));
  tearDown(() => root.deleteSync(recursive: true));

  void config(String yaml) =>
      File('${root.path}/morphix.yaml').writeAsStringSync(yaml);

  test('expands variants only within the registered page', () {
    const prefix = 'capture:\n  variants:\n    pkg/page/ready:\n      ';
    config('${prefix}loading: Carregando');
    expect(loadCaptureVariants(root), {
      'pkg/page/ready': {'pkg/page/loading': 'Carregando'}
    });
    for (final invalid in [
      'ready: Outra',
      '../other: Outra',
      'empty: []',
      'empty: Um\n      error: Um',
      'error: Um\n      error: Dois'
    ]) {
      config('$prefix$invalid');
      expect(() => loadCaptureVariants(root), throwsFormatException);
    }
  });

  test('loads configured brand resources', () {
    config('''capture:
  brands:
    indigo: material_icons_default
    jade: material_icons_eco
''');
    expect(loadCaptureBrandConfig(root), {
      'indigo': 'material_icons_default',
      'jade': 'material_icons_eco',
    });
    for (final value in ['Jade: bad resource!', 'jade: ""', 'jade: [eco]']) {
      config('capture:\n  brands:\n    $value\n');
      expect(() => loadCaptureBrandConfig(root), throwsFormatException);
    }
  });

  test('loads block maps and scalar lists', () {
    config('''
title: Test
capture:
  factories:
    sources:
      - packages/pix/lib/pix.dart
      - lib/other.dart
    provided: [PixRepository]
    manual:
      - OptionalManualType
''');
    final value = loadCaptureFactories(root)!;
    expect(value.sources, ['packages/pix/lib/pix.dart', 'lib/other.dart']);
    expect(value.provided, ['PixRepository']);
    expect(value.manual, ['OptionalManualType']);
  });

  test('no opt-in leaves factories disabled', () {
    expect(loadCaptureFactories(root), isNull);
    config('title: Test\ntitle: Another\n');
    expect(loadCaptureFactories(root), isNull);
    config('title: Test\ncapture:\n  other: value\n');
    expect(loadCaptureFactories(root), isNull);
  });

  test('rejects invalid or ambiguous configuration', () {
    for (final yaml in [
      'capture:\n  factories:\n    sources: []\n',
      'capture:\n  factories:\n    sources: [lib/a.dart]\ncapture:\n  other: value\n',
      'capture:\n  factories:\n    sources: [lib/a.dart]\n    manual: null\n',
      'capture:\n  factories:\n    sources: lib/a.dart\n',
      'capture:\n  factories:\n    sources: [lib/a.dart, lib/a.dart]\n',
      'capture:\n  factories:\n    sources: [../a.dart]\n',
      'capture:\n  factories:\n    sources: [/tmp/a.dart]\n',
      'capture:\n  factories:\n    sources: [lib/a.dart]\n    extra: []\n',
      'capture:\n  factories:\n    sources: [lib/a.dart]\n    sources: [lib/b.dart]\n',
      'capture:\n  factories:\n    sources: [lib/a.dart]\n    provided: [foo.Bar]\n',
      'capture:\n  factories:\n    sources: [lib/a.dart]\n    provided: [Foo]\n    manual: [Foo]\n',
      'capture: {factories: {sources: [lib/a.dart]}}\n',
    ]) {
      config(yaml);
      expect(() => loadCaptureFactories(root), throwsFormatException,
          reason: yaml);
    }
  });

  test('setup requires explicit config and rejects invalid options', () async {
    expect(
        await runCaptureCommand('capture', ['setup', '--dir', root.path]), 64);
    expect(await runCaptureCommand('capture', ['setup', '--flow', 'pix']), 64);
    expect(Directory('${root.path}/.dart_tool').existsSync(), isFalse);
  });
}
