import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';

MorphixCiConfig _parse(String yaml) =>
    MorphixCiConfig.fromYaml(yaml, rootDir: '/repo');

Matcher _configInvalid(String key) => throwsA(
  isA<MorphixCiError>()
      .having((e) => e.code, 'code', MorphixCiCode.configInvalid)
      .having((e) => e.message, 'message', contains(key)),
);

void main() {
  group('ai.token_check and ai.triage config', () {
    test('defaults without the ai block', () {
      final ai = _parse('title: X\n').ai;
      expect(ai.enabled, isFalse);
      expect(ai.tokenCheck.enabled, isTrue);
      expect(ai.tokenCheck.colorDistance, 10.0);
      expect(ai.tokenCheck.classes, isEmpty);
      expect(ai.triageLargeStoryPercent, 50.0);
    });

    test('defaults with only ai.enabled', () {
      final ai = _parse('ai:\n  enabled: true\n').ai;
      expect(ai.enabled, isTrue);
      expect(ai.tokenCheck.enabled, isTrue);
      expect(ai.tokenCheck.colorDistance, 10.0);
      expect(ai.triageLargeStoryPercent, 50.0);
    });

    test('token_check accepts a scalar', () {
      final off = _parse('ai:\n  enabled: true\n  token_check: false\n').ai;
      expect(off.tokenCheck.enabled, isFalse);
      final on = _parse('ai:\n  enabled: true\n  token_check: yes\n').ai;
      expect(on.tokenCheck.enabled, isTrue);
    });

    test('token_check accepts a full map', () {
      final ai = _parse(
        'ai:\n'
        '  enabled: true\n'
        '  token_check:\n'
        '    enabled: true\n'
        '    color_distance: 6.5\n'
        '    classes:\n'
        '      DsGap: spacing\n'
        '      DsCorner: RADIUS\n'
        '  triage:\n'
        '    large_story_percent: 30\n'
        '    other: ignored\n',
      ).ai;
      expect(ai.tokenCheck.enabled, isTrue);
      expect(ai.tokenCheck.colorDistance, 6.5);
      expect(ai.tokenCheck.classes, {'DsGap': 'spacing', 'DsCorner': 'radius'});
      expect(ai.triageLargeStoryPercent, 30.0);
    });

    test('invalid values throw MX-102 naming the key', () {
      expect(
        () => _parse('ai:\n  token_check:\n    color_distance: -1\n'),
        _configInvalid('ai.token_check.color_distance'),
      );
      expect(
        () => _parse('ai:\n  token_check:\n    color_distance: abc\n'),
        _configInvalid('ai.token_check.color_distance'),
      );
      expect(
        () => _parse('ai:\n  token_check:\n    classes:\n      DsGap: size\n'),
        _configInvalid('ai.token_check.classes.DsGap'),
      );
      expect(
        () => _parse('ai:\n  triage:\n    large_story_percent: 0\n'),
        _configInvalid('ai.triage.large_story_percent'),
      );
      expect(
        () => _parse('ai:\n  token_check: maybe\n'),
        _configInvalid('ai.token_check'),
      );
    });

    test('MX-705 is registered', () {
      expect(MorphixCiCode.tokenCheckFailed.code, 'MX-705');
    });
  });

  group('doctor axes hint', () {
    MorphixDoctorReport doctorFor(String yaml) {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_ai_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
      return runMorphixDoctor(rootDir: root);
    }

    test('mentions the token check when ai is enabled', () {
      final on = doctorFor('ai:\n  enabled: true\n');
      final axes = on.checks.firstWhere((c) => c.id == 'axes');
      expect(axes.detail, 'graph: desligado, ai: ligado, figma: desligado');
      expect(axes.hint, contains('checagem de tokens ligada'));

      final off = doctorFor('ai:\n  enabled: true\n  token_check: false\n');
      final hint = off.checks.firstWhere((c) => c.id == 'axes').hint;
      expect(hint, contains('checagem de tokens desligada'));
    });
  });
}
