import 'dart:io';

import 'package:test/test.dart';

/// `morphix_mcp` lives next to `morphix` but must stay independent of it
/// (docs/plans/ai-pr-context.md, M1) and read-only.
void main() {
  test('packages/morphix does not depend on the MCP packages', () {
    final pubspec = File('../morphix/pubspec.yaml').readAsStringSync();
    expect(pubspec, isNot(contains('dart_mcp')));
    expect(pubspec, isNot(contains('morphix_mcp')));
  });

  test('lib/ never writes: no POST, PUT, PATCH or DELETE', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    expect(files, isNotEmpty);
    final writes = RegExp(
      r'''\.(post|put|patch|delete|send)\(|['"](POST|PUT|PATCH|DELETE)['"]''',
    );
    for (final f in files) {
      expect(writes.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
    }
  });

  test('yaml_subset.dart is a copy of ci_yaml.dart', () {
    final copy = File('lib/src/yaml_subset.dart').readAsLinesSync();
    final original = File(
      '../morphix/lib/src/ci/ci_yaml.dart',
    ).readAsLinesSync();
    expect(copy.take(3).join('\n'), contains('Copied from'));
    expect(copy.skip(3).toList(), original);
  });
}
