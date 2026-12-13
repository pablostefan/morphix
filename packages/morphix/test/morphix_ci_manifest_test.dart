import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_build.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('morphix_manifest_test_');
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  test('a valid manifest with an empty components list is available', () {
    final path = '${tempDir.path}/manifest.json';
    File(path).writeAsStringSync('{"components": []}');

    expect(readManifestComponentsIfValid(path), isEmpty);
  });

  test('a missing or invalid components list is unavailable', () {
    final missing = '${tempDir.path}/missing.json';
    final invalid = '${tempDir.path}/invalid.json';
    final missingComponents = '${tempDir.path}/missing_components.json';
    final invalidComponents = '${tempDir.path}/invalid_components.json';
    File(invalid).writeAsStringSync('{');
    File(missingComponents).writeAsStringSync('{}');
    File(invalidComponents).writeAsStringSync('{"components": [null]}');

    expect(readManifestComponentsIfValid(missing), isNull);
    expect(readManifestComponentsIfValid(invalid), isNull);
    expect(readManifestComponentsIfValid(missingComponents), isNull);
    expect(readManifestComponentsIfValid(invalidComponents), isNull);
  });
}
