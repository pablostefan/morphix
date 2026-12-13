import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_tokens.dart';
import 'package:morphix/src/ci/ci_triage.dart';

/// A token edit (DsSpacing.lg 18 → 19) and a hardcoded padding in DsBadge.
const _diff = r'''
diff --git a/lib/src/tokens.dart b/lib/src/tokens.dart
--- a/lib/src/tokens.dart
+++ b/lib/src/tokens.dart
@@ -1,3 +1,3 @@
 abstract final class DsSpacing {
-  static const double lg = 18;
+  static const double lg = 19;
 }
diff --git a/lib/src/ds_badge.dart b/lib/src/ds_badge.dart
--- a/lib/src/ds_badge.dart
+++ b/lib/src/ds_badge.dart
@@ -10,3 +10,3 @@
     return Container(
-      padding: const EdgeInsets.all(DsSpacing.sm),
+      padding: const EdgeInsets.all(17),
     );
''';

Map<String, Object?> _comp(String id, String path) => {
      'id': id,
      'title': id,
      'sourcePaths': [path],
      'stories': [
        {'id': 'primary', 'name': 'Primary'},
      ],
    };

Map<String, Object?> _visual(String status, double pct) => {
      'status': status,
      'maxContentDiffPercent': pct,
      'stories': {
        'primary': {
          'status': status,
          'contentDiffPercent': pct,
          'variants': {
            'light': {'status': status},
          },
        },
      },
    };

final _head = [
  _comp('ds_card', 'lib/src/ds_card.dart'),
  _comp('ds_badge', 'lib/src/ds_badge.dart'),
  _comp('ds_chip', 'lib/src/ds_chip.dart'),
  _comp('ds_list', 'lib/src/ds_list.dart'),
];

final _impact = GraphImpact.fromJson({
  'schemaVersion': 1,
  'baseAvailable': true,
  'maxDepth': 3,
  'changed': [
    {
      'id': 't#DsSpacing',
      'name': 'DsSpacing',
      'kind': 'token',
      'change': 'modified',
      'file': 'lib/src/tokens.dart',
    },
    {
      'id': 'b#DsBadge',
      'name': 'DsBadge',
      'kind': 'widget',
      'change': 'modified',
      'file': 'lib/src/ds_badge.dart',
      'component': 'ds_badge',
    },
  ],
  'components': {
    'ds_card': {
      'role': 'dependent',
      'via': ['t#DsSpacing'],
      'path': ['DsCard', 'DsSpacing'],
      'depth': 1,
    },
    'ds_list': {
      'role': 'dependent',
      'via': ['t#DsSpacing'],
      'path': ['DsList', 'DsSpacing'],
      'depth': 1,
    },
    'ds_badge': {'role': 'changed'},
  },
});

ExplainResult _explain({
  double cardPercent = 3.2,
  bool graph = true,
  TokenTable? tokens,
}) {
  final files = parseUnifiedDiff(_diff);
  return explainChanges(
    sha: 'h',
    baseSha: 'b',
    changes: {'ds_badge': ComponentChange.modified},
    head: _head,
    base: _head,
    report: {
      'components': {
        'ds_card': _visual('changed', cardPercent),
        'ds_badge': _visual('changed', 4),
        'ds_chip': _visual('changed', 1.1),
        'ds_list': _visual('unchanged', 0),
      },
    },
    changedFiles: [for (final f in files) f.path],
    impact: graph ? _impact : null,
    loadDiffs: (paths) => [
      for (final f in files)
        if (paths.contains(f.path)) f,
    ],
    tokens: tokens,
  );
}

ComponentExplanation _of(ExplainResult r, String id) =>
    r.components.firstWhere((c) => c.id == id);

List<String> _codes(ComponentExplanation c) => [
      for (final r in c.triage!.reasons) r.code,
    ];

FileExplanation _file(String path, {List<CodeLiteral> literals = const []}) =>
    FileExplanation(
      path: path,
      change: FileChangeKinds.modified,
      literals: literals,
    );

void main() {
  group('explainChanges triage (graph)', () {
    test('a literal in the own file explains the change', () {
      final badge = _of(_explain(), 'ds_badge');
      expect(badge.verdict, TriageVerdicts.intentional);
      expect(_codes(badge), [TriageSignals.literalExplains]);
    });

    test('a dependent explained by the token it reads', () {
      final card = _of(_explain(), 'ds_card');
      expect(card.verdict, TriageVerdicts.intentional);
      expect(_codes(card), [TriageSignals.dependencyExplains]);
      expect(card.triage!.reasons.single.text, contains('via `DsSpacing`'));
    });

    test('pixels changed with no code or dependency change: review', () {
      final chip = _of(_explain(), 'ds_chip');
      expect(chip.verdict, TriageVerdicts.review);
      expect(_codes(chip), [TriageSignals.unexpectedPixels]);
    });

    test('a dependent whose pixels did not change is info only', () {
      final list = _of(_explain(), 'ds_list');
      expect(list.verdict, TriageVerdicts.unknown);
      expect(_codes(list), [TriageSignals.dependentNoPixels]);
    });

    test('a small value change that repaints most of a story: review', () {
      final card = _of(_explain(cardPercent: 62), 'ds_card');
      expect(card.verdict, TriageVerdicts.review);
      expect(_codes(card), [
        TriageSignals.dependencyExplains,
        TriageSignals.diffExceedsLiterals,
      ]);
      expect(card.triage!.reasons.last.story, 'primary');
    });

    test('verdict and reason codes reach morphix-review.json', () {
      final review = _explain().reviewComponents()['ds_chip']!;
      expect(review['verdict'], 'review');
      expect(review['reasons'], ['unexpected_pixels']);
      final json =
          (_explain().toJson()['components']! as Map)['ds_chip'] as Map;
      expect(
        (json['reasons'] as List).single,
        containsPair('effect', 'review'),
      );
    });
  });

  group('explainChanges triage (no graph)', () {
    test('unexpected pixels still review, with the graph hint', () {
      final chip = _of(_explain(graph: false), 'ds_chip');
      expect(chip.verdict, TriageVerdicts.review);
      expect(chip.triage!.reasons.single.text, contains('enable `graph`'));
    });
  });

  group('triageComponent rules', () {
    final literal = CodeLiteral(
      file: 'lib/a.dart',
      kind: LiteralKinds.color,
      before: 'Color(0xFF000000)',
      after: 'Color(0xFFFFFFFF)',
      line: 3,
      baseLine: 3,
      name: 'color',
    );

    test('added is intentional, removed asks for review', () {
      expect(
        triageComponent(
          outcome: ExplainOutcomes.added,
          visualStatus: 'added',
          files: const [],
          stories: const [],
          graph: true,
        ).verdict,
        TriageVerdicts.intentional,
      );
      expect(
        triageComponent(
          outcome: ExplainOutcomes.removed,
          visualStatus: 'removed',
          files: const [],
          stories: const [],
          graph: true,
        ).verdict,
        TriageVerdicts.review,
      );
    });

    test('no visual comparison or no diff: unknown', () {
      for (final outcome in [
        ExplainOutcomes.explained,
        ExplainOutcomes.noDiff,
      ]) {
        final t = triageComponent(
          outcome: outcome,
          visualStatus: null,
          files: [
            _file('lib/a.dart', literals: [literal]),
          ],
          stories: const [],
          graph: true,
          role: ImpactRoles.changed,
        );
        expect(t.verdict, TriageVerdicts.unknown);
        expect(t.shown, isEmpty);
      }
    });

    test('code changed without literals: structural, unknown', () {
      final t = triageComponent(
        outcome: ExplainOutcomes.explained,
        visualStatus: 'changed',
        files: [
          const FileExplanation(
            path: 'lib/a.dart',
            change: FileChangeKinds.modified,
            otherChanges: true,
          ),
        ],
        stories: const [],
        graph: true,
        role: ImpactRoles.changed,
      );
      expect(t.verdict, TriageVerdicts.unknown);
      expect(t.reasons.single.code, TriageSignals.structuralChange);
    });

    test('linked by the graph but no code change read: review', () {
      final t = triageComponent(
        outcome: ExplainOutcomes.noCause,
        visualStatus: 'changed',
        files: const [],
        stories: const [],
        graph: true,
        role: ImpactRoles.dependent,
      );
      expect(t.reasons.single.code, TriageSignals.causeOutsideEvidence);
      expect(t.verdict, TriageVerdicts.review);
    });

    test('uncertain path adds context without moving the verdict', () {
      final t = triageComponent(
        outcome: ExplainOutcomes.explained,
        visualStatus: 'changed',
        files: [
          _file('lib/a.dart', literals: [literal]),
        ],
        stories: const [],
        graph: true,
        role: ImpactRoles.dependent,
        uncertain: true,
        path: const ['DsCard', 'DsTile'],
      );
      expect(t.verdict, TriageVerdicts.intentional);
      expect(t.reasons.map((r) => r.code), [
        TriageSignals.dependencyExplains,
        TriageSignals.uncertainPath,
      ]);
    });

    test('without graph the own files decide changed vs dependent', () {
      final own = triageComponent(
        outcome: ExplainOutcomes.codeOnly,
        visualStatus: 'unchanged',
        files: [
          _file('lib/a.dart', literals: [literal]),
        ],
        stories: const [],
        graph: false,
        ownFiles: const {'lib/a.dart'},
      );
      expect(own.reasons.single.code, TriageSignals.codeNoPixels);
      final dep = triageComponent(
        outcome: ExplainOutcomes.codeOnly,
        visualStatus: 'unchanged',
        files: [
          _file('lib/tokens.dart', literals: [literal]),
        ],
        stories: const [],
        graph: false,
        ownFiles: const {'lib/a.dart'},
      );
      expect(dep.reasons.single.code, TriageSignals.dependentNoPixels);
    });

    test('thresholds are options', () {
      final t = triageComponent(
        outcome: ExplainOutcomes.explained,
        visualStatus: 'changed',
        files: [
          _file(
            'lib/a.dart',
            literals: [
              const CodeLiteral(
                file: 'lib/a.dart',
                kind: LiteralKinds.number,
                before: '12',
                after: '13',
                line: 4,
                baseLine: 4,
              ),
            ],
          ),
        ],
        stories: const [StoryFact(id: 's', name: 'S', percent: 20)],
        graph: true,
        role: ImpactRoles.changed,
        options: const TriageOptions(largeStoryPercent: 15),
      );
      expect(t.verdict, TriageVerdicts.review);
    });

    Triage one(String kind, String before, String after) => triageComponent(
          outcome: ExplainOutcomes.explained,
          visualStatus: 'changed',
          files: [
            _file(
              'lib/a.dart',
              literals: [
                CodeLiteral(
                  file: 'lib/a.dart',
                  kind: kind,
                  before: before,
                  after: after,
                  line: 4,
                  baseLine: 4,
                  name: 'padding',
                ),
              ],
            ),
          ],
          stories: const [StoryFact(id: 's', name: 'S', percent: 62)],
          graph: true,
          role: ImpactRoles.changed,
        );

    test('a value call is small when only its numbers changed', () {
      final edge = one(
        LiteralKinds.code,
        'EdgeInsets.symmetric(horizontal: 12, vertical: 5)',
        'EdgeInsets.symmetric(horizontal: 13, vertical: 5)',
      );
      expect(edge.reasons.map((r) => r.code), [
        TriageSignals.literalExplains,
        TriageSignals.diffExceedsLiterals,
      ]);
      // A hex digit is not a small number; a token swap is not a number.
      for (final (kind, before, after) in [
        (LiteralKinds.color, 'Color(0xFF000000)', 'Color(0xFF000001)'),
        (
          LiteralKinds.code,
          'EdgeInsets.all(12)',
          'EdgeInsets.all(DsSpacing.md)',
        ),
        (LiteralKinds.code, 'EdgeInsets.all(12)', 'EdgeInsets.only(top: 12)'),
        (LiteralKinds.number, '12', '40'),
      ]) {
        final t = one(kind, before, after);
        expect(t.verdict, TriageVerdicts.intentional, reason: before);
        expect(t.reasons.map((r) => r.code), [TriageSignals.literalExplains]);
      }
    });

    test('a token replaced by a number is a value change', () {
      final t = one(LiteralKinds.code, 'DsSpacing.md', '12');
      expect(t.reasons.first.code, TriageSignals.literalExplains);
      // A renamed identifier is not a value.
      expect(
        one(LiteralKinds.code, 'label', 'padding').reasons.single.code,
        TriageSignals.structuralChange,
      );
    });
  });

  group('comment block', () {
    test('triage lines, review count and token notes', () {
      final tokens = parseTokenSources({
        'lib/src/tokens.dart': 'abstract final class DsSpacing {\n'
            '  static const double sm = 8;\n'
            '  static const double lg = 19;\n'
            '}\n',
      });
      final details = buildExplainDetails(_explain(tokens: tokens))!;
      expect(
        details.summary,
        'O que mudou no código (4 componentes, 1 para revisar, 1 observação(ões) de token)',
      );
      final body = details.render(60000);
      expect(body, contains('- Triagem: **revisar**: pixels changed'));
      expect(body, contains('- Triagem: provavelmente intencional: '));
      expect(
          body,
          contains(
              '**Verificação de tokens** (apenas observações, nunca bloqueia)'));
      expect(
        body,
        contains(
          '- `lib/src/ds_badge.dart:11` `padding: 17` is not in DsSpacing; '
          'nearest token: `DsSpacing.lg` (19)',
        ),
      );
    });

    test('token notes are dropped before any component entry', () {
      final tokens = parseTokenSources({
        'lib/src/tokens.dart':
            'abstract final class DsSpacing { static const lg = 19; }',
      });
      final details = buildExplainDetails(_explain(tokens: tokens))!;
      final full = details.render(60000);
      // Room for every entry, not for the token section.
      final body =
          details.render(full.indexOf('**Verificação de tokens**') + 20);
      expect(body, isNot(contains('**Verificação de tokens**')));
      expect(body, isNot(contains('…and')));
    });

    test('without token check, explain.json has no tokenCheck', () {
      expect(_explain().toJson().containsKey('tokenCheck'), isFalse);
      final tokens = parseTokenSources({
        'lib/src/tokens.dart':
            'abstract final class DsSpacing { static const lg = 19; }',
      });
      final json = _explain(tokens: tokens).toJson()['tokenCheck']! as Map;
      expect(json['tokens'], 1);
      expect(json['owners'], {
        'spacing': ['DsSpacing'],
      });
      expect(((json['findings'] as List).single as Map)['components'], [
        'ds_badge',
      ]);
    });
  });
}
