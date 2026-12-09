import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_errors.dart';

MorphixCiConfig _parse(String yaml) =>
    MorphixCiConfig.fromYaml(yaml, rootDir: '/repo');

Matcher _configInvalid(String key) => throwsA(
  isA<MorphixCiError>()
      .having((e) => e.code, 'code', MorphixCiCode.configInvalid)
      .having((e) => e.message, 'message', contains(key)),
);

void main() {
  group('optional axes config', () {
    test('all axes are disabled without blocks', () {
      final config = _parse('title: X\n');
      expect(config.graph.enabled, isFalse);
      expect(config.ai.enabled, isFalse);
      expect(config.figma.enabled, isFalse);
    });

    test('each block enables only its own axis', () {
      final graph = _parse('graph:\n  enabled: true\n');
      expect(graph.graph.enabled, isTrue);
      expect(graph.ai.enabled, isFalse);
      expect(graph.figma.enabled, isFalse);

      final ai = _parse('ai:\n  enabled: true\n');
      expect(ai.graph.enabled, isFalse);
      expect(ai.ai.enabled, isTrue);
      expect(ai.figma.enabled, isFalse);

      final figma = _parse('figma:\n  enabled: true\n');
      expect(figma.graph.enabled, isFalse);
      expect(figma.ai.enabled, isFalse);
      expect(figma.figma.enabled, isTrue);
    });

    test('enabled accepts yes, ON and 0', () {
      final config = _parse(
        'graph:\n  enabled: yes\nai:\n  enabled: ON\nfigma:\n  enabled: 0\n',
      );
      expect(config.graph.enabled, isTrue);
      expect(config.ai.enabled, isTrue);
      expect(config.figma.enabled, isFalse);
    });

    test('an empty block is accepted and disabled', () {
      final config = _parse('graph:\n');
      expect(config.graph.enabled, isFalse);
    });

    test('an invalid enabled value throws MX-102 naming the key', () {
      expect(
        () => _parse('figma:\n  enabled: maybe\n'),
        _configInvalid('figma.enabled'),
      );
    });

    test('a scalar block throws MX-102 naming the key', () {
      expect(() => _parse('ai: true\n'), _configInvalid('ai'));
    });

    test('unknown keys inside a block are ignored', () {
      final config = _parse('graph:\n  enabled: true\n  gate: strict\n');
      expect(config.graph.enabled, isTrue);
    });

    test('axes do not change the diff config', () {
      const diffYaml = 'diff:\n  enabled: false\n  fail_on_changes: true\n';
      final base = _parse(diffYaml);
      final withAxes = _parse(
        '${diffYaml}graph:\n  enabled: true\nai:\n  enabled: true\n'
        'figma:\n  enabled: true\n',
      );
      expect(withAxes.diff.enabled, base.diff.enabled);
      expect(withAxes.diff.failOnChanges, base.diff.failOnChanges);
      expect(withAxes.diff.themes, base.diff.themes);
      expect(withAxes.diff.width, base.diff.width);
      expect(withAxes.diff.scope, base.diff.scope);
    });
  });

  group('diff.scope affected', () {
    test('scope: affected is read', () {
      expect(_parse('diff:\n  scope: affected\n').diff.scope, 'affected');
    });

    test('an unknown scope falls back to auto', () {
      expect(_parse('diff:\n  scope: nearby\n').diff.scope, 'auto');
    });

    test('affected_on_global defaults to all', () {
      expect(_parse('title: X\n').diff.affectedOnGlobal, 'all');
      expect(_parse('diff:\n  scope: affected\n').diff.affectedOnGlobal, 'all');
    });

    test('affected_on_global accepts readers', () {
      final config = _parse('diff:\n  affected_on_global: readers\n');
      expect(config.diff.affectedOnGlobal, 'readers');
    });

    test('an invalid affected_on_global throws MX-102 naming the key', () {
      expect(
        () => _parse('diff:\n  affected_on_global: everything\n'),
        _configInvalid('affected_on_global'),
      );
    });
  });
}
