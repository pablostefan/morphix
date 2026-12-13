import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_review.dart';
import 'package:morphix/src/ci/ci_tokens.dart';
import 'package:morphix/src/ci/ci_triage.dart';

/// End-to-end scenarios of the deterministic explanation (A0), the triage
/// (A0.5) and the token check (A0.6) over fixture files that mimic the real
/// a local design-system fixture (`test/fixtures/explain_scenarios/`).

const _fixtures = 'test/fixtures/explain_scenarios';
const _root = 'fixtures/sample_ds/lib/src';
const _button = '$_root/widgets/actions/ds_button.dart';
const _stories = '$_root/widgets/ds_button_stories.dart';
const _card = '$_root/widgets/surfaces/ds_card.dart';
const _badge = '$_root/widgets/feedback/ds_badge.dart';
const _spacing = '$_root/tokens/ds_spacing.dart';

String _fixture(String name) => File('$_fixtures/$name').readAsStringSync();

Object? _json(String name) => jsonDecode(_fixture(name));

Map<String, Object?> _comp(
  String id,
  String title,
  String path, {
  List<String> previews = const [],
}) =>
    {
      'id': id,
      'title': title,
      'sourcePaths': [path],
      'previewFiles': previews,
      'stories': [
        {'id': 'primary', 'name': 'Primary'},
      ],
    };

final _button0 = _comp('ds_button', 'DsButton', _button, previews: [_stories]);
final _card0 = _comp('ds_card', 'DsCard', _card);
final _badge0 = _comp('ds_badge', 'DsBadge', _badge);

/// `report.json` with pixels changed only in [pixels]; [percent] replaces the
/// content diff of every changed story.
Map<String, Object?> _report(Set<String> pixels, double? percent) {
  final report = _json('report.json')! as Map<String, Object?>;
  final comps = report['components']! as Map<String, Object?>;
  for (final id in comps.keys.toList()) {
    if (!pixels.contains(id)) {
      comps[id] = {'status': 'unchanged', 'maxContentDiffPercent': 0};
    } else if (percent != null) {
      final comp = comps[id]! as Map<String, Object?>;
      comp['maxContentDiffPercent'] = percent;
      final stories = comp['stories']! as Map<String, Object?>;
      (stories['primary']! as Map<String, Object?>)['contentDiffPercent'] =
          percent;
    }
  }
  return report;
}

/// Runs [explainChanges] over fixture files. [diff] is a `.diff` fixture
/// (null: no code change), [pixels] the components whose pixels changed in
/// `report.json`, [changes] the components the manifest diff touched.
ExplainResult _scenario({
  String? diff,
  Set<String> pixels = const {},
  Map<String, ComponentChange> changes = const {},
  double? percent,
  Object? impact,
  bool report = true,
  bool diffFails = false,
  List<Map<String, Object?>>? head,
  List<Map<String, Object?>>? base,
  TriageOptions triage = const TriageOptions(),
  TokenTable? tokens,
}) {
  final files =
      diff == null ? const <FileDiff>[] : parseUnifiedDiff(_fixture(diff));
  final all = [_button0, _card0, _badge0];
  return explainChanges(
    sha: 'head1',
    baseSha: 'base1',
    changes: changes,
    head: head ?? all,
    base: base ?? all,
    report: report ? _report(pixels, percent) : null,
    changedFiles: [for (final f in files) f.path],
    impact: impact == null ? null : GraphImpact.fromJson(impact),
    graphPrefix: 'fixtures/sample_ds',
    triageOptions: triage,
    tokens: tokens,
    loadDiffs: (paths) => diffFails
        ? null
        : [
            for (final f in files)
              if (paths.contains(f.path)) f,
          ],
  );
}

ComponentExplanation _of(ExplainResult result, String id) =>
    result.components.firstWhere((c) => c.id == id);

/// `explain` sub-object of `morphix-review.json` of [id].
Map<String, Object?> _review(ExplainResult result, String id) =>
    result.reviewComponents()[id]!;

String _render(ExplainResult result) =>
    buildExplainDetails(result)!.render(60000);

Map<String, ComponentChange> _modified(Iterable<String> ids) => {
      for (final id in ids) id: ComponentChange.modified,
    };

TokenTable _designTable() => parseTokenSources(
      {
        '$_root/tokens/ds_radius.dart': _fixture('ds_radius.dart.txt'),
        '$_root/tokens/ds_colors.dart': _fixture('ds_colors.dart.txt'),
        '$_root/tokens/ds_motion.dart': _fixture('ds_motion.dart.txt'),
        '$_root/theme/ds_theme.dart': _fixture('ds_theme.dart.txt'),
      },
      themeFiles: {'$_root/theme/ds_theme.dart'},
    );

void main() {
  group('A0 acceptance scenarios', () {
    test('color changed in DsButton', () {
      final r = _scenario(
        diff: 'color.diff',
        pixels: {'ds_button'},
        changes: _modified(['ds_button']),
      );
      final c = _of(r, 'ds_button');
      expect(c.outcome, ExplainOutcomes.explained);
      expect(_review(r, 'ds_button')['verdict'], 'intentional');
      expect(_review(r, 'ds_button')['reasons'], ['literal_explains']);
      expect(
        _render(r),
        contains(
          '- `$_button:44` background: `Color(0xFF2563EB)` → '
          '`Color(0xFF16A34A)`',
        ),
      );
    });

    test('padding of DsCard moves off DsSpacing.lg', () {
      final r = _scenario(
        diff: 'padding.diff',
        pixels: {'ds_card'},
        changes: _modified(['ds_card']),
      );
      expect(_of(r, 'ds_card').outcome, ExplainOutcomes.explained);
      expect(_review(r, 'ds_card')['verdict'], 'intentional');
      expect(_review(r, 'ds_card')['reasons'], ['literal_explains']);
      expect(
        _render(r),
        contains('`EdgeInsets.all(DsSpacing.lg)` → `EdgeInsets.all(17)`'),
      );
    });

    test('radius token swapped from md to pill', () {
      final r = _scenario(
        diff: 'radius.diff',
        pixels: {'ds_badge'},
        changes: _modified(['ds_badge']),
      );
      expect(_of(r, 'ds_badge').outcome, ExplainOutcomes.explained);
      expect(_review(r, 'ds_badge')['verdict'], 'intentional');
      expect(_review(r, 'ds_badge')['reasons'], ['literal_explains']);
      expect(_render(r), contains('`DsRadius.md` → `DsRadius.pill`'));
    });

    test('prop removed from DsButton', () {
      final r = _scenario(
        diff: 'prop_removed.diff',
        pixels: {'ds_button'},
        changes: _modified(['ds_button']),
      );
      expect(_of(r, 'ds_button').outcome, ExplainOutcomes.explained);
      expect(_review(r, 'ds_button')['verdict'], 'intentional');
      expect(_review(r, 'ds_button')['reasons'], ['literal_explains']);
      expect(_render(r), contains('`elevation` removido (antes: `0`)'));
    });

    test('comment-only change has no visual change', () {
      final r = _scenario(
        diff: 'comment_only.diff',
        changes: _modified(['ds_card']),
      );
      expect(_of(r, 'ds_card').outcome, ExplainOutcomes.noVisualChange);
      expect(_review(r, 'ds_card')['verdict'], 'unknown');
      expect(_review(r, 'ds_card')['reasons'], ['cosmetic_only']);
      final details = buildExplainDetails(r)!;
      expect(details.summary, 'O que mudou no código (sem alteração visual)');
      expect(
        details.render(60000),
        contains(
          'sem alteração visual; apenas comentários ou formatação mudaram em '
          '`ds_card.dart`',
        ),
      );
    });
  });

  group('triage with the impact graph', () {
    test('token edit explains the pixels of a dependent', () {
      final r = _scenario(
        diff: 'token_edit.diff',
        pixels: {'ds_card'},
        impact: _json('impact.json'),
      );
      final c = _of(r, 'ds_card');
      expect(c.outcome, ExplainOutcomes.explained);
      expect(_review(r, 'ds_card')['verdict'], 'intentional');
      expect(_review(r, 'ds_card')['reasons'], ['dependency_explains']);
      expect(_render(r), contains('via `DsSpacing` explains the change'));
      expect(_render(r),
          contains('- Caminho da alteração: `DsCard` → `DsSpacing`'));
    });

    test('a dependent with no changed pixel only gets context', () {
      final r = _scenario(
        diff: 'token_edit.diff',
        pixels: {'ds_card'},
        impact: _json('impact.json'),
      );
      expect(_of(r, 'ds_badge').outcome, ExplainOutcomes.codeOnly);
      expect(_review(r, 'ds_badge')['verdict'], 'unknown');
      expect(_review(r, 'ds_badge')['reasons'], ['dependent_no_pixels']);
      expect(_render(r), contains('the stories may not exercise it'));
    });

    test('pixels outside the impact are unexpected', () {
      final r = _scenario(
        diff: 'token_edit.diff',
        pixels: {'ds_button'},
        impact: _json('impact.json'),
      );
      expect(_of(r, 'ds_button').outcome, ExplainOutcomes.noCause);
      expect(_review(r, 'ds_button')['verdict'], 'review');
      expect(_review(r, 'ds_button')['reasons'], ['unexpected_pixels']);
      expect(_render(r), contains('- Triagem: **revisar**: pixels changed'));
      expect(buildExplainDetails(r)!.summary, contains('1 para revisar'));
    });

    test('without the graph the text asks for it', () {
      final r = _scenario(diff: 'token_edit.diff', pixels: {'ds_button'});
      expect(_review(r, 'ds_button')['verdict'], 'review');
      expect(_review(r, 'ds_button')['reasons'], ['unexpected_pixels']);
      expect(_render(r), contains('enable `graph`'));
    });

    test('a global theme change explains its components', () {
      final r = _scenario(
        diff: 'token_edit.diff',
        pixels: {'ds_card'},
        impact: _json('impact_global.json'),
      );
      expect(_of(r, 'ds_card').outcome, ExplainOutcomes.explained);
      expect(_review(r, 'ds_card')['verdict'], 'intentional');
      expect(_review(r, 'ds_card')['reasons'], ['dependency_explains']);
      expect(_of(r, 'ds_card').path, isEmpty);
      // A global change is one line, not a list of dependents (G1): a
      // component it reaches without changed pixels is not explained.
      expect(r.reviewComponents().containsKey('ds_badge'), isFalse);
    });

    test('an uncertain path is context and keeps the verdict', () {
      final plain = _scenario(
        diff: 'token_edit.diff',
        pixels: {'ds_card'},
        impact: _json('impact.json'),
      );
      final json = _json('impact.json')! as Map<String, Object?>;
      final comps = json['components']! as Map<String, Object?>;
      (comps['ds_card']! as Map<String, Object?>)['uncertain'] = true;
      final r = _scenario(
        diff: 'token_edit.diff',
        pixels: {'ds_card'},
        impact: json,
      );
      expect(_review(r, 'ds_card')['reasons'], [
        'dependency_explains',
        'uncertain_path',
      ]);
      expect(
        _review(r, 'ds_card')['verdict'],
        _review(plain, 'ds_card')['verdict'],
      );
      expect(_render(r), contains('picked at runtime'));
    });

    test('a comment-only dependency cannot explain the pixels', () {
      final r = _scenario(
        diff: 'token_comment.diff',
        pixels: {'ds_card'},
        impact: _json('impact.json'),
      );
      expect(_of(r, 'ds_card').outcome, ExplainOutcomes.noCause);
      expect(_review(r, 'ds_card')['verdict'], 'review');
      expect(_review(r, 'ds_card')['reasons'], ['cause_outside_evidence']);
    });
  });

  group('triage signals without a graph', () {
    test('small numeric change with a large story', () {
      final r = _scenario(
        diff: 'small_number.diff',
        pixels: {'ds_badge'},
        changes: _modified(['ds_badge']),
        percent: 62,
      );
      expect(_review(r, 'ds_badge')['verdict'], 'review');
      expect(_review(r, 'ds_badge')['reasons'], [
        'literal_explains',
        'diff_exceeds_literals',
      ]);
      expect(
        _render(r),
        contains('`Primary` changed 62.0% for small value changes only'),
      );
    });

    test('largeStoryPercent changes the outcome', () {
      ExplainResult run(TriageOptions options) => _scenario(
            diff: 'small_number.diff',
            pixels: {'ds_badge'},
            changes: _modified(['ds_badge']),
            percent: 20,
            triage: options,
          );
      final byDefault = run(const TriageOptions());
      expect(_review(byDefault, 'ds_badge')['verdict'], 'intentional');
      expect(_review(byDefault, 'ds_badge')['reasons'], ['literal_explains']);
      final strict = run(const TriageOptions(largeStoryPercent: 15));
      expect(_review(strict, 'ds_badge')['verdict'], 'review');
      expect(_review(strict, 'ds_badge')['reasons'], [
        'literal_explains',
        'diff_exceeds_literals',
      ]);
    });

    test('a new file is a structural change', () {
      final r = _scenario(
        diff: 'new_file.diff',
        pixels: {'ds_badge'},
        changes: _modified(['ds_badge']),
      );
      expect(_review(r, 'ds_badge')['verdict'], 'unknown');
      expect(_review(r, 'ds_badge')['reasons'], ['structural_change']);
    });

    test('code changed but no story changed', () {
      final r = _scenario(
        diff: 'color.diff',
        changes: _modified(['ds_button']),
      );
      expect(_of(r, 'ds_button').outcome, ExplainOutcomes.codeOnly);
      expect(_review(r, 'ds_button')['verdict'], 'unknown');
      expect(_review(r, 'ds_button')['reasons'], ['code_no_pixels']);
      expect(_render(r), contains('a story for the new behavior may be'));
    });

    test('no visual comparison', () {
      final r = _scenario(
        diff: 'color.diff',
        changes: _modified(['ds_button']),
        report: false,
      );
      expect(_review(r, 'ds_button')['verdict'], 'unknown');
      expect(_review(r, 'ds_button')['reasons'], ['no_visual_comparison']);
      expect(_render(r), contains('sem comparação visual'));
    });

    test('no code diff', () {
      final r = _scenario(
        diff: 'color.diff',
        pixels: {'ds_button'},
        changes: _modified(['ds_button']),
        diffFails: true,
      );
      expect(_of(r, 'ds_button').outcome, ExplainOutcomes.noDiff);
      expect(_review(r, 'ds_button')['verdict'], 'unknown');
      expect(_review(r, 'ds_button')['reasons'], ['no_code_diff']);
    });

    test('added component is intentional', () {
      final r = _scenario(
        changes: {'ds_badge': ComponentChange.added},
        base: [_button0, _card0],
      );
      expect(_of(r, 'ds_badge').outcome, ExplainOutcomes.added);
      expect(_review(r, 'ds_badge')['verdict'], 'intentional');
      expect(_review(r, 'ds_badge')['reasons'], ['component_added']);
    });

    test('removed component asks for review', () {
      final r = _scenario(
        changes: {'ds_badge': ComponentChange.removed},
        head: [_button0, _card0],
      );
      expect(_of(r, 'ds_badge').outcome, ExplainOutcomes.removed);
      expect(_review(r, 'ds_badge')['verdict'], 'review');
      expect(_review(r, 'ds_badge')['reasons'], ['component_removed']);
      expect(_render(r), contains('component removed'));
    });
  });

  group('token check', () {
    test('fixture DsSpacing: off the scale, on the scale, skipped files', () {
      final repo = Directory.current.path;
      final table = loadTokenTable(
        repoRoot: repo,
        packageDir: 'fixtures/sample_ds',
      );
      final r = _scenario(
        diff: 'token_values.diff',
        pixels: {'ds_card'},
        changes: _modified(['ds_button']),
        impact: _json('impact.json'),
        tokens: table,
      );
      final findings = r.tokenCheck!.findings;
      // The token file and the story file hold values too, but are skipped.
      expect({for (final f in findings) f.file}, {_card});
      expect(findings.map((f) => f.status), [
        TokenFindingStatus.offScale,
        TokenFindingStatus.matchesToken,
      ]);
      expect(
        findings.first.message,
        '`padding: 17` is not in DsSpacing; nearest token: `DsSpacing.lg` '
        '(18)',
      );
      expect(findings.last.nearest!.ref, 'DsSpacing.md');
      expect(
        findings.last.message,
        '`SizedBox(height: 12)` hardcodes `DsSpacing.md` (12); use the token',
      );
      expect(_render(r),
          contains('**Verificação de tokens** (apenas observações, nunca'));
      expect(
        buildExplainDetails(r)!.summary,
        contains('2 observação(ões) de token'),
      );
    });

    test('colors, radius and motion from fixture token sources', () {
      final table = _designTable();
      final r = _scenario(
        diff: 'design_values.diff',
        pixels: {'ds_badge'},
        changes: _modified(['ds_badge']),
        tokens: table,
      );
      final byLabel = {
        for (final f in r.tokenCheck!.findings) f.value.label: f,
      };
      expect(byLabel.keys, {
        'Color(0xFF2A62FF)',
        'Color(0xFF3366FF)',
        'Color(0xFF123456)',
        'BorderRadius.circular(13)',
        'Duration(milliseconds: 220)',
      });

      final same = byLabel['Color(0xFF2A62FF)']!;
      expect(same.status, TokenFindingStatus.matchesToken);
      expect(same.nearest!.ref, 'DsColors.primary');

      final close = byLabel['Color(0xFF3366FF)']!;
      expect(close.status, TokenFindingStatus.offScale);
      expect(close.nearest!.ref, 'DsColors.primary');
      expect(close.message, contains('ΔE'));

      final far = byLabel['Color(0xFF123456)']!;
      expect(far.status, TokenFindingStatus.noCloseToken);

      final radius = byLabel['BorderRadius.circular(13)']!;
      expect(radius.status, TokenFindingStatus.offScale);
      expect(radius.nearest!.ref, 'DsRadius.md');

      final motion = byLabel['Duration(milliseconds: 220)']!;
      expect(motion.status, TokenFindingStatus.offScale);
      expect(motion.nearest!.ref, 'DsMotion.standard');
      expect(motion.message, contains('`DsMotion.standard` (250ms)'));
    });

    test('theme ColorScheme colors join the table', () {
      final refs = {for (final t in _designTable().tokens) t.ref};
      expect(refs, containsAll(['DsColors.primary', 'colorScheme.primary']));
    });

    test('explain.json names the component that owns the file', () {
      final r = _scenario(
        diff: 'design_values.diff',
        pixels: {'ds_badge'},
        changes: _modified(['ds_badge']),
        tokens: _designTable(),
      );
      final check = r.toJson()['tokenCheck']! as Map<String, Object?>;
      final findings = check['findings']! as List;
      expect(findings, hasLength(5));
      for (final f in findings) {
        expect((f as Map)['components'], ['ds_badge']);
      }
    });
  });

  group('comment budget', () {
    ExplainResult many() {
      final table = parseTokenSources({
        '$_root/tokens/ds_spacing.dart': _fixture('ds_spacing.dart.txt'),
      });
      final ids = [for (var i = 0; i < 30; i++) 'c$i'];
      final diff = StringBuffer();
      for (final id in ids) {
        final n = int.parse(id.substring(1));
        // 20 components hardcode a value off the scale, 10 only a size.
        final value =
            n < 20 ? 'padding: const EdgeInsets.all(17),' : 'width: 200,';
        diff.write(
          'diff --git a/lib/$id.dart b/lib/$id.dart\n'
          '--- a/lib/$id.dart\n'
          '+++ b/lib/$id.dart\n'
          '@@ -4,1 +4,1 @@\n'
          '-  ${n < 20 ? 'padding: const EdgeInsets.all(8),' : 'width: 100,'}\n'
          '+  $value\n',
        );
      }
      final files = parseUnifiedDiff(diff.toString());
      final head = [
        for (final id in ids) _comp(id, id.toUpperCase(), 'lib/$id.dart'),
      ];
      return explainChanges(
        sha: 'h',
        baseSha: 'b',
        changes: _modified(ids),
        head: head,
        base: head,
        report: null,
        changedFiles: [for (final f in files) f.path],
        loadDiffs: (paths) => [
          for (final f in files)
            if (paths.contains(f.path)) f,
        ],
        tokens: table,
      );
    }

    test('tokens are cut before any component', () {
      final result = many();
      expect(result.components, hasLength(30));
      expect(result.tokenCheck!.findings, hasLength(20));
      final details = buildExplainDetails(result)!;
      final full = details.render(60000);
      expect(full, contains('**Verificação de tokens**'));
      // One character short of everything: the token section goes first.
      final budget = full.length - 1;
      final text = details.render(budget);
      expect(text.length, lessThanOrEqualTo(budget));
      expect(text, isNot(contains('**Verificação de tokens**')));
      for (var i = 0; i < 30; i++) {
        expect(text, contains('(`c$i`)'));
      }
    });

    test('a tiny budget returns text longer than the budget', () {
      final details = buildExplainDetails(many())!;
      expect(details.render(200).length, greaterThan(200));
    });
  });

  group('json outputs', () {
    test('explain.json and morphix-review.json have no null', () {
      final r = _scenario(
        diff: 'token_values.diff',
        pixels: {'ds_card'},
        changes: _modified(['ds_card', 'ds_button']),
        impact: _json('impact.json'),
        tokens: parseTokenSources({_spacing: _fixture('ds_spacing.dart.txt')}),
      );
      final explain = r.toJson();
      expect(explain['schemaVersion'], 1);
      expect(jsonEncode(explain), isNot(contains('null')));
      expect(explain.toString(), isNot(contains('null')));

      final review = buildReview(
        sha: 'head1',
        baseSha: 'base1',
        visualEnabled: true,
        changes: _modified(['ds_card', 'ds_button']),
        report: _report({'ds_card'}, null),
      ).withAxis('explain', r.reviewAxis(), components: r.reviewComponents());
      final json = review.toJson();
      expect(json['schemaVersion'], 1);
      // `impact: null` and `figma: null` are the F0 convention for an axis
      // with no data; the explain sub-objects never hold null.
      final comps = json['components']! as Map<String, Object?>;
      expect(comps.keys, containsAll(['ds_card', 'ds_button']));
      for (final comp in comps.values) {
        final explain = (comp! as Map<String, Object?>)['explain'];
        expect(explain, isA<Map<String, Object?>>());
        expect(jsonEncode(explain), isNot(contains('null')));
      }
      final card = comps['ds_card']! as Map<String, Object?>;
      expect((card['explain']! as Map)['reasons'], isA<List>());
    });
  });
}
