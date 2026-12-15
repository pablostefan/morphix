import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_tokens.dart';

/// Token sources shaped like `morphix_design_system` (DsSpacing) plus the
/// radius, color and motion classes a bigger DS has.
const _tokens = '''
/// Escala de espaçamento.
abstract final class DsSpacing {
  static const double sm = 8; // small
  static const double md = 12;
  static const double lg = 18;
  static const xl = lg;
}

@immutable
abstract final class DsRadius {
  const DsRadius._();
  static const double md = 12, pill = 999;
  static const BorderRadius card = BorderRadius.all(Radius.circular(16));
}

abstract final class DsColors {
  static const Color primary = Color(0xFF2962FF);
  static const danger = Color.fromARGB(255, 229, 57, 53);
}

abstract final class DsMotion {
  static const fast = Duration(milliseconds: 150);
  static const slow = Duration(milliseconds: 300);
}

class NotTokens {
  final int a = 1;
  static const double x = 4;
}
''';

const _theme = '''
ThemeData light() => ThemeData(
  colorScheme: const ColorScheme.light(
    primary: Color(0xFF00897B),
    surface: Color(0xFFFFFFFF),
  ),
);
''';

TokenTable _table({Set<String>? names}) => parseTokenSources(
  {
    'lib/src/tokens/ds_tokens.dart': _tokens,
    'lib/src/theme/ds_theme.dart': _theme,
  },
  names: names,
  themeFiles: {'lib/src/theme/ds_theme.dart'},
);

CodeLiteral _lit(
  String after, {
  String? name,
  String kind = LiteralKinds.code,
  String file = 'lib/src/widgets/ds_card.dart',
  int? line = 28,
}) => CodeLiteral(
  file: file,
  kind: kind,
  before: '',
  after: after,
  line: line,
  name: name,
);

void main() {
  group('parseTokenSources', () {
    test('reads spacing, radius, color and duration tokens', () {
      final byRef = {for (final t in _table().tokens) t.ref: t};
      expect(byRef['DsSpacing.lg']!.category, TokenCategories.spacing);
      expect(byRef['DsSpacing.lg']!.value, 18);
      expect(byRef['DsSpacing.lg']!.line, 5);
      expect(byRef['DsRadius.md']!.category, TokenCategories.radius);
      expect(byRef['DsRadius.pill']!.value, 999);
      expect(byRef['DsRadius.card']!.value, 16);
      expect(byRef['DsColors.primary']!.valueText, '0xFF2962FF');
      expect(byRef['DsColors.danger']!.valueText, '0xFFE53935');
      expect(byRef['DsMotion.fast']!.valueText, '150ms');
    });

    test('annotated members retain the spacing scale and source lines', () {
      const source = """abstract final class DsSpacing {
  static const double xs = 4;
  static const double md = 16;
  @Deprecated('Use DsSpacing.md instead.')
  static const double medium = md;
  static const double lg = 24;
}
""";
      for (final names in [
        null,
        {'DsSpacing'},
      ]) {
        final table = parseTokenSources({
          'lib/spacing.dart': source,
        }, names: names);
        final byRef = {for (final t in table.tokens) t.ref: t};
        expect(
          byRef.keys,
          containsAll([
            'DsSpacing.xs',
            'DsSpacing.md',
            'DsSpacing.medium',
            'DsSpacing.lg',
          ]),
        );
        expect(byRef['DsSpacing.medium']!.value, 16);
        expect(byRef['DsSpacing.medium']!.line, 5);
        expect(byRef['DsSpacing.lg']!.line, 6);
        final findings = checkTokens([
          _lit(
            'EdgeInsets.symmetric(horizontal: 21, vertical: 17)',
            name: 'padding',
          ),
        ], table);
        expect(findings, hasLength(2));
      }
    });

    test('resolves aliases inside the class', () {
      final xl = _table().tokens.firstWhere((t) => t.ref == 'DsSpacing.xl');
      expect(xl.category, TokenCategories.spacing);
      expect(xl.value, 18);
    });

    test('a class with instance members is not a token class', () {
      expect(_table().tokens.where((t) => t.owner == 'NotTokens'), isEmpty);
    });

    test('theme colors are named by their ColorScheme argument', () {
      final refs = {for (final t in _table().tokens) t.ref};
      expect(refs, containsAll(['colorScheme.primary', 'colorScheme.surface']));
    });

    test('with graph names only those declarations are read', () {
      final table = _table(names: {'DsSpacing'});
      expect(
        {for (final t in table.tokens) t.owner},
        {'DsSpacing', 'ds_theme.dart'},
      );
    });

    test('files hold only the sources that produced tokens', () {
      final table = parseTokenSources({
        'lib/src/tokens/ds_spacing.dart': _tokens,
        'lib/src/widgets/ds_card.dart': 'class DsCard { final x = 1; }',
      });
      expect(table.files, {'lib/src/tokens/ds_spacing.dart'});
    });

    test('class names map to a category when the name does not say it', () {
      final table = parseTokenSources(
        {'lib/gap.dart': 'abstract final class DsGap { static const s = 6; }'},
        classCategories: {'DsGap': TokenCategories.spacing},
      );
      expect(table.tokens.single.category, TokenCategories.spacing);
    });

    test('loadTokenTable scans lib/ of a local app fixture', () {
      final repo = Directory.current.path;
      final table = loadTokenTable(
        repoRoot: repo,
        packageDir: 'fixtures/sample_ds',
      );
      expect(
        table.of(TokenCategories.spacing).map((t) => t.ref),
        containsAll(['DsSpacing.sm', 'DsSpacing.md', 'DsSpacing.lg']),
      );
    });
  });

  group('hardcodedValues', () {
    test('EdgeInsets.all keeps the argument name of the literal', () {
      final v = hardcodedValues(_lit('EdgeInsets.all(17)', name: 'padding'));
      expect(v.single.category, TokenCategories.spacing);
      expect(v.single.label, 'padding: 17');
    });

    test('named EdgeInsets arguments; token references are skipped', () {
      final v = hardcodedValues(
        _lit('EdgeInsets.symmetric(horizontal: 18, vertical: DsSpacing.sm)'),
      );
      expect(v.single.label, 'horizontal: 18');
    });

    test('colors, radii, durations and gaps', () {
      final v = hardcodedValues(
        _lit(
          'Container(color: Color(0xFF2A62FF), borderRadius: '
          'BorderRadius.circular(13), child: SizedBox(height: 10))',
        ),
      );
      expect(
        {for (final x in v) x.category},
        {
          TokenCategories.color,
          TokenCategories.radius,
          TokenCategories.spacing,
        },
      );
      final d = hardcodedValues(_lit('Duration(seconds: 1, milliseconds: 5)'));
      expect(d.single.value, 1005);
    });

    test('a bare number counts only for spacing or radius names', () {
      expect(
        hardcodedValues(_lit('17', name: 'gap', kind: LiteralKinds.number)),
        hasLength(1),
      );
      expect(
        hardcodedValues(_lit('200', name: 'width', kind: LiteralKinds.number)),
        isEmpty,
      );
    });

    test('values the Base already had are not new', () {
      final v = hardcodedValues(
        const CodeLiteral(
          file: 'lib/a.dart',
          kind: LiteralKinds.code,
          before: 'EdgeInsets.symmetric(horizontal: 12, vertical: 5)',
          after: 'EdgeInsets.symmetric(horizontal: 13, vertical: 5)',
          line: 4,
          baseLine: 4,
          name: 'padding',
        ),
      );
      expect(v.single.label, 'horizontal: 13');
    });

    test('a gap call around a changed argument says it is spacing', () {
      CodeLiteral arg(String? call) => CodeLiteral(
        file: 'lib/a.dart',
        kind: LiteralKinds.code,
        before: 'DsSpacing.md',
        after: '12',
        line: 4,
        baseLine: 4,
        name: 'height',
        call: call,
      );
      expect(
        hardcodedValues(arg('SizedBox(height: 12)')).single.label,
        'SizedBox(height: 12)',
      );
      expect(hardcodedValues(arg('Gap(12)')).single.label, 'Gap(12)');
      // A sized child or no call: `height` alone is a size.
      expect(hardcodedValues(arg(null)), isEmpty);
      expect(hardcodedValues(arg('SizedBox(height: 12, child: x)')), isEmpty);
    });

    test('the A0 extraction keeps the gap call of a changed argument', () {
      List<CodeLiteral> literals(String before, String after) =>
          explainFileDiff(
            parseUnifiedDiff(
              'diff --git a/lib/a.dart b/lib/a.dart\n'
              '--- a/lib/a.dart\n'
              '+++ b/lib/a.dart\n'
              '@@ -1,1 +1,1 @@\n'
              '-    $before\n'
              '+    $after\n',
            ).single,
          ).literals;
      final gap = literals(
        'const SizedBox(height: DsSpacing.md),',
        'const SizedBox(height: 12),',
      ).single;
      expect(gap.call, 'SizedBox(height: 12)');
      final box = literals(
        'Container(height: DsSpacing.md),',
        'Container(height: 12),',
      ).single;
      expect(box.call, isNull);
      expect(gap.toJson().containsKey('call'), isFalse);
    });

    test('fractions, negatives and tween bounds are not sizes', () {
      for (final (after, name) in [
        ('0.5', 'radius'),
        ('-4', 'padding'),
        ('1.2', 'end'),
        ('8', 'start'),
      ]) {
        expect(
          hardcodedValues(_lit(after, name: name, kind: LiteralKinds.number)),
          isEmpty,
          reason: '$name: $after',
        );
      }
      expect(hardcodedValues(_lit('EdgeInsets.only(left: -4)')), isEmpty);
      expect(hardcodedValues(_lit('Radius.circular(-2)')), isEmpty);
    });

    test('removed values, zero, tokens and redacted values are ignored', () {
      expect(hardcodedValues(_lit('EdgeInsets.all(17)', line: null)), isEmpty);
      expect(hardcodedValues(_lit('EdgeInsets.all(0)')), isEmpty);
      expect(hardcodedValues(_lit('DsRadius.md', kind: 'token')), isEmpty);
      expect(hardcodedValues(_lit(redactedValue)), isEmpty);
    });
  });

  group('checkTokens', () {
    List<TokenFinding> check(List<CodeLiteral> literals) =>
        checkTokens(literals, _table());

    test('a value off the scale names the nearest token', () {
      final f = check([_lit('EdgeInsets.all(17)', name: 'padding')]).single;
      expect(f.status, TokenFindingStatus.offScale);
      expect(f.nearest!.ref, 'DsSpacing.lg');
      expect(
        f.message,
        '`padding: 17` is not in DsSpacing; nearest token: `DsSpacing.lg` '
        '(18)',
      );
    });

    test('a value equal to a token asks for the token', () {
      final f = check([_lit('18', name: 'gap', kind: 'number')]).single;
      expect(f.status, TokenFindingStatus.matchesToken);
      expect(f.message, contains('hardcodes `DsSpacing.lg` (18)'));
      expect(
        checkTokens(
          [_lit('18', name: 'gap', kind: 'number')],
          _table(),
          options: const TokenCheckOptions(reportExact: false),
        ),
        isEmpty,
      );
    });

    test('ties go to the smaller token, deterministically', () {
      // 15 is 3 from md (12) and 3 from lg (18).
      final f = check([_lit('15', name: 'gap', kind: 'number')]).single;
      expect(f.nearest!.ref, 'DsSpacing.md');
    });

    test('colors: same, close and far', () {
      final same = check([_lit('Color(0xFF2A62FF)')]).single;
      expect(same.status, TokenFindingStatus.matchesToken);
      expect(same.nearest!.ref, 'DsColors.primary');
      final close = check([_lit('Color(0xFF3366FF)')]).single;
      expect(close.status, TokenFindingStatus.offScale);
      expect(close.nearest!.ref, 'DsColors.primary');
      expect(close.message, contains('ΔE'));
      final far = check([_lit('Color(0xFF123456)')]).single;
      expect(far.status, TokenFindingStatus.noCloseToken);
    });

    test('alpha counts in the color distance', () {
      expect(colorDistance(0xFF2962FF, 0xFF2962FF), 0);
      expect(colorDistance(0x802962FF, 0xFF2962FF), greaterThan(40));
    });

    test('durations and radii use their own scales', () {
      final fs = check([
        _lit('Duration(milliseconds: 200)'),
        _lit('BorderRadius.circular(13)'),
      ]);
      // Same line: sorted by label.
      expect(fs.map((f) => f.nearest!.ref), ['DsRadius.md', 'DsMotion.fast']);
    });

    test('token files, skipped files and empty categories are ignored', () {
      expect(
        check([
          _lit(
            '17',
            name: 'gap',
            kind: 'number',
            file: 'lib/src/tokens/ds_tokens.dart',
          ),
        ]),
        isEmpty,
      );
      expect(
        checkTokens(
          [_lit('EdgeInsets.all(17)', name: 'padding')],
          _table(),
          skipFiles: {'lib/src/widgets/ds_card.dart'},
        ),
        isEmpty,
      );
      final spacingOnly = parseTokenSources({
        'lib/s.dart':
            'abstract final class DsSpacing { static const lg = 18; }',
      });
      expect(checkTokens([_lit('Color(0xFF123456)')], spacingOnly), isEmpty);
    });

    test('one finding per file, line and label, sorted', () {
      final fs = check([
        _lit('EdgeInsets.all(17)', name: 'padding', line: 30),
        _lit('EdgeInsets.all(17)', name: 'padding', line: 30),
        _lit('EdgeInsets.all(5)', name: 'padding', line: 4),
      ]);
      expect(fs.map((f) => f.line), [4, 30]);
    });

    test('json has the stable fields', () {
      final f = check([_lit('EdgeInsets.all(17)', name: 'padding')]).single;
      expect(f.withComponents(['ds_card']).toJson(), {
        'file': 'lib/src/widgets/ds_card.dart',
        'line': 28,
        'category': 'spacing',
        'value': '17',
        'label': 'padding: 17',
        'status': 'off_scale',
        'nearest': {'ref': 'DsSpacing.lg', 'value': '18', 'distance': 1.0},
        'components': ['ds_card'],
        'message':
            '`padding: 17` is not in DsSpacing; nearest token: '
            '`DsSpacing.lg` (18)',
      });
    });
  });
}
