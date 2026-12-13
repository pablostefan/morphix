import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_impact.dart';
import 'package:morphix/src/ci/ci_report.dart';
import 'package:morphix/src/ci/ci_review.dart';

/// A PR that changes padding, color, a radius token, adds and removes a
/// prop, edits a token value and touches a file only in comments.
const _prDiff = r'''
diff --git a/lib/src/ds_button.dart b/lib/src/ds_button.dart
index 1111111..2222222 100644
--- a/lib/src/ds_button.dart
+++ b/lib/src/ds_button.dart
@@ -38,9 +38,10 @@ class DsButton extends StatelessWidget {
     return Container(
-      padding: EdgeInsets.all(8),
-      color: Color(0xFF2196F3),
-      borderRadius: BorderRadius.circular(DsRadius.md),
+      padding: EdgeInsets.symmetric(horizontal: 12),
+      color: Color(0xFF4CAF50),
+      borderRadius: BorderRadius.circular(DsRadius.pill),
+      elevation: 2,
       duration: const Duration(milliseconds: 200),
-      shadow: true,
       child: child,
     );
@@ -60,3 +61,3 @@
-  // old comment
+  // new comment
   static const double size = 12;
diff --git a/lib/src/tokens.dart b/lib/src/tokens.dart
--- a/lib/src/tokens.dart
+++ b/lib/src/tokens.dart
@@ -1,3 +1,3 @@
 class DsRadius {
-  static const double md = 12;
+  static const double md = 28;
 }
diff --git a/lib/src/ds_card.dart b/lib/src/ds_card.dart
--- a/lib/src/ds_card.dart
+++ b/lib/src/ds_card.dart
@@ -1,4 +1,5 @@
-/// Old doc.
+/// New doc
+/// with two lines.
 class DsCard {
-  final int a = 1;  // trailing
+  final int a   = 1;
 }
''';

Map<String, Object?> _comp(String id, String title, String path) => {
      'id': id,
      'title': title,
      'sourcePaths': [path],
      'stories': [
        {'id': 'primary', 'name': 'Primary'},
      ],
    };

final _head = [
  _comp('ds_button', 'Button', 'lib/src/ds_button.dart'),
  _comp('ds_card', 'Card', 'lib/src/ds_card.dart'),
];

final _report = <String, Object?>{
  'summary': {'changedComponents': 1, 'maxContentDiffPercent': 6.8},
  'components': {
    'ds_button': {
      'status': 'changed',
      'maxContentDiffPercent': 6.8,
      'stories': {
        'primary': {
          'status': 'changed',
          'contentDiffPercent': 6.8,
          'variants': {
            'light': {'status': 'changed'},
            'dark': {'status': 'changed'},
          },
        },
      },
    },
    'ds_card': {'status': 'unchanged', 'maxContentDiffPercent': 0},
  },
};

ExplainResult _explain({
  String diff = _prDiff,
  Map<String, Object?>? report,
  GraphImpact? impact,
  bool diffFails = false,
}) {
  final files = parseUnifiedDiff(diff);
  return explainChanges(
    sha: 'head1',
    baseSha: 'base1',
    changes: {
      'ds_button': ComponentChange.modified,
      'ds_card': ComponentChange.modified,
    },
    head: _head,
    base: _head,
    report: report ?? _report,
    changedFiles: [for (final f in files) f.path],
    impact: impact,
    loadDiffs: (paths) => diffFails
        ? null
        : [
            for (final f in files)
              if (paths.contains(f.path)) f,
          ],
    readFile: (path) => path == 'lib/src/ds_button.dart'
        ? "import 'tokens.dart';\nimport 'package:flutter/material.dart';\n"
        : null,
  );
}

void main() {
  group('parseUnifiedDiff', () {
    test('reads files, change kinds and line numbers', () {
      final files = parseUnifiedDiff(_prDiff);
      expect(
        [for (final f in files) f.path],
        [
          'lib/src/ds_button.dart',
          'lib/src/tokens.dart',
          'lib/src/ds_card.dart',
        ],
      );
      final hunk = files.first.hunks.first;
      expect(hunk.oldStart, 38);
      expect(hunk.newStart, 38);
      final added = hunk.lines.where((l) => l.kind == '+').toList();
      expect(added.first.newLine, 39);
      expect(files.first.hunks[1].newStart, 61);
    });

    test('new, removed and renamed files', () {
      final files = parseUnifiedDiff('''
diff --git a/lib/a.dart b/lib/a.dart
new file mode 100644
--- /dev/null
+++ b/lib/a.dart
@@ -0,0 +1 @@
+class A {}
diff --git a/lib/b.dart b/lib/b.dart
deleted file mode 100644
--- a/lib/b.dart
+++ /dev/null
@@ -1 +0,0 @@
-class B {}
diff --git a/lib/c.dart b/lib/d.dart
similarity index 90%
rename from lib/c.dart
rename to lib/d.dart
''');
      expect(
        [for (final f in files) '${f.path}:${f.change}'],
        ['lib/a.dart:added', 'lib/b.dart:removed', 'lib/d.dart:renamed'],
      );
      expect(files.last.oldPath, 'lib/c.dart');
    });
  });

  group('explainFileDiff', () {
    test('extracts literal Base → Head values', () {
      final button = explainFileDiff(parseUnifiedDiff(_prDiff).first);
      final byName = {for (final l in button.literals) l.name: l};
      expect(button.cosmetic, isFalse);
      expect(byName['padding']!.before, 'EdgeInsets.all(8)');
      expect(byName['padding']!.after, 'EdgeInsets.symmetric(horizontal: 12)');
      expect(byName['color']!.kind, LiteralKinds.color);
      expect(byName['color']!.after, 'Color(0xFF4CAF50)');
      expect(byName['borderRadius']!.kind, LiteralKinds.token);
      expect(byName['borderRadius']!.before, 'DsRadius.md');
      expect(byName['borderRadius']!.after, 'DsRadius.pill');
      expect(byName['borderRadius']!.line, 41);
      expect(byName['elevation']!.kind, LiteralKinds.propAdded);
      expect(byName['elevation']!.after, '2');
      expect(byName['shadow']!.kind, LiteralKinds.propRemoved);
      expect(byName['shadow']!.line, isNull);
      expect(byName['shadow']!.baseLine, 43);
    });

    test('a token value edit is a number with its declaration name', () {
      final tokens = explainFileDiff(parseUnifiedDiff(_prDiff)[1]);
      expect(tokens.literals.single.kind, LiteralKinds.number);
      expect(tokens.literals.single.name, 'md');
      expect(tokens.literals.single.before, '12');
      expect(tokens.literals.single.after, '28');
    });

    test('comments and whitespace only is cosmetic', () {
      final card = explainFileDiff(parseUnifiedDiff(_prDiff)[2]);
      expect(card.cosmetic, isTrue);
      expect(card.literals, isEmpty);
    });
  });

  group('explainChanges', () {
    test('without graph: own files and direct imports, partial', () {
      final result = _explain();
      final button = result.components.first;
      expect(button.id, 'ds_button');
      expect(button.evidence, EvidenceSources.imports);
      expect(button.partial, isTrue);
      expect(
        [for (final f in button.files) f.path],
        ['lib/src/ds_button.dart', 'lib/src/tokens.dart'],
      );
      expect(button.outcome, ExplainOutcomes.explained);
      expect(button.stories.single.themes, ['light', 'dark']);
      expect(
        button.headline,
        contains('Color(0xFF2196F3) → Color(0xFF4CAF50)'),
      );
    });

    test('comment-only change with no pixel change says no visual change', () {
      final card = _explain().components.firstWhere((c) => c.id == 'ds_card');
      expect(card.outcome, ExplainOutcomes.noVisualChange);
      expect(card.headline, startsWith('No visual change'));
      expect(card.confidence, 'high');
    });

    test('pixels changed with only cosmetic code: no cause found', () {
      final report = {
        'components': {
          'ds_card': {'status': 'changed', 'maxContentDiffPercent': 1.2},
        },
      };
      final card = _explain(
        report: report,
      ).components.firstWhere((c) => c.id == 'ds_card');
      expect(card.outcome, ExplainOutcomes.noCause);
      expect(card.confidence, 'low');
    });

    test('git diff unavailable is reported, not thrown', () {
      final result = _explain(diffFails: true);
      expect(result.components.map((c) => c.outcome).toSet(), {
        ExplainOutcomes.noDiff,
      });
    });

    test('with graph: files of the changed symbols on the path', () {
      final impact = GraphImpact.fromJson({
        'schemaVersion': 1,
        'baseAvailable': true,
        'maxDepth': 3,
        'changed': [
          {
            'id': 'tokens.dart#DsRadius',
            'name': 'DsRadius',
            'kind': 'token',
            'change': 'modified',
            'file': 'lib/src/tokens.dart',
          },
        ],
        'components': {
          'ds_button': {
            'role': 'dependent',
            'via': ['tokens.dart#DsRadius'],
            'path': ['DsButton', 'DsRadius'],
            'depth': 1,
          },
        },
      });
      final button = _explain(
        impact: impact,
      ).components.firstWhere((c) => c.id == 'ds_button');
      expect(button.evidence, EvidenceSources.graph);
      expect(button.partial, isFalse);
      expect(button.path, ['DsButton', 'DsRadius']);
      expect(button.files.map((f) => f.path), contains('lib/src/tokens.dart'));
      expect(button.confidence, 'high');
    });

    test('review axis and explain.json', () {
      final result = _explain();
      expect(result.reviewAxis().toJson(), {
        'enabled': true,
        'mode': 'deterministic',
        'components': 2,
      });
      expect(result.reviewComponents()['ds_button']!.keys, [
        'verdict',
        'confidence',
        'headline',
        'reasons',
      ]);
      final json = result.toJson();
      expect(json['schemaVersion'], 1);
      expect(json['mode'], 'deterministic');
      final button = (json['components']! as Map)['ds_button'] as Map;
      expect(button['affects'], ['primary']);
      final det = button['deterministic'] as Map;
      expect((det['literals'] as List), isNotEmpty);
      expect(det['visual'], {
        'status': 'changed',
        'maxContentDiffPercent': 6.8,
      });
      expect(det['path'], isEmpty);
    });

    test('absent facts are omitted, never written as null', () {
      final noReport = _explain(report: {'components': <String, Object?>{}});
      final button =
          (noReport.toJson()['components']! as Map)['ds_button'] as Map;
      final det = button['deterministic'] as Map;
      expect(det.containsKey('visual'), isFalse);
      final card = (noReport.toJson()['components']! as Map)['ds_card'] as Map;
      expect(card.toString(), isNot(contains('null')));
    });
  });

  group('buildExplainDetails', () {
    test('null without explanation', () {
      expect(buildExplainDetails(null), isNull);
    });

    test('renders the explain block with values and stories', () {
      final details = buildExplainDetails(_explain())!;
      expect(details.block, CommentBlock.explain);
      expect(details.summary, 'O que mudou no código (2 componentes)');
      final body = details.render(maxCommentLength);
      expect(body, contains('**Button** (`ds_button`): 6.80% em Primary'));
      expect(
        body,
        contains(
          '- `lib/src/ds_button.dart:41` borderRadius: `DsRadius.md` → '
          '`DsRadius.pill`',
        ),
      );
      expect(body, contains('`lib/src/ds_button.dart:43 (Base)` `shadow`'));
      expect(body,
          contains('sem alteração visual; apenas comentários ou formatação'));
      expect(body, contains('_Evidências parciais'));
    });

    test('a block that does not fit falls back to the stub', () {
      final details = buildExplainDetails(_explain())!;
      expect(details.render(200).length, greaterThan(200));
    });
  });

  group('literal edge cases (A0 review)', () {
    FileExplanation one(String minus, String plus) => explainFileDiff(
          FileDiff.fromPatch(
              'lib/x.dart', '@@ -1,1 +1,1 @@\n-$minus\n+$plus\n'),
        );

    test('a negative number is one value, not a lone operator', () {
      final f = one('  letterSpacing: -0.5,', '  letterSpacing: 0.5,');
      expect(f.otherChanges, isFalse);
      expect(f.literals.single.kind, LiteralKinds.number);
      expect(f.literals.single.before, '-0.5');
      expect(f.literals.single.after, '0.5');
    });

    test('const and trailing commas alone are cosmetic', () {
      expect(
        one(
          '  padding: const EdgeInsets.all(8),',
          '  padding: EdgeInsets.all(8),',
        ).cosmetic,
        isTrue,
      );
      final rewrap = explainFileDiff(
        FileDiff.fromPatch('lib/x.dart', '''
@@ -1,2 +1,5 @@
-    return Padding(padding: const EdgeInsets.all(8), child: Text('hi'));
+    return Padding(
+      padding: EdgeInsets.all(8),
+      child: Text('hi'),
+    );
   }
'''),
      );
      expect(rewrap.cosmetic, isTrue);
    });

    test('a value split over lines reads as one line', () {
      final f = explainFileDiff(
        FileDiff.fromPatch('lib/x.dart', '''
@@ -1,2 +1,5 @@
-      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
+      padding: const EdgeInsets.symmetric(
+        horizontal: 16,
+        vertical: 4,
+      ),
       child: child,
'''),
      );
      expect(f.literals.single.name, 'padding');
      expect(
        f.literals.single.before,
        'EdgeInsets.symmetric(horizontal: 8, vertical: 4)',
      );
      expect(
        f.literals.single.after,
        'EdgeInsets.symmetric(horizontal: 16, vertical: 4)',
      );
    });

    test('binary minus stays an operator', () {
      final f = one('  width: size - 4,', '  width: size - 8,');
      expect(f.literals.single.before, '4');
      expect(f.literals.single.after, '8');
    });

    test('secret-looking values and secret names are redacted', () {
      final key = one(
        "  url: 'https://user:pass@example.com',",
        "  url: 'https://example.com',",
      );
      expect(key.literals.single.before, redactedValue);
      expect(key.literals.single.after, "'https://example.com'");

      final named = one("  apiKey: 'abc',", "  apiKey: 'def',");
      expect(named.literals.single.before, redactedValue);
      expect(named.literals.single.after, redactedValue);

      final token = one('  radius: DsRadius.md,', '  radius: DsRadius.pill,');
      expect(token.literals.single.after, 'DsRadius.pill');
    });

    test('a removed value cites its Base line as baseLine in causes', () {
      final result = _explain();
      final json = result.toJson();
      final button = (json['components']! as Map)['ds_button'] as Map;
      final causes = (button['causes'] as List).cast<Map>();
      final shadow = causes.firstWhere((c) => c['before'] == 'true');
      expect(shadow.containsKey('line'), isFalse);
      expect(shadow['baseLine'], 43);
    });
  });

  group('PR comment', () {
    const ctx = CiContext(
      provider: CiProvider.github,
      event: CiEvent.pullRequest,
      branch: 'feat/a',
      sha: 'head1',
      baseBranch: 'main',
      baseSha: 'base1',
      prNumber: '7',
      prUrl: 'https://github.com/o/r/pull/7',
    );
    const config = MorphixCiConfig(rootDir: '/r');

    String comment({
      List<CommentDetails> details = const [],
      ReviewAxes? axes,
    }) =>
        buildPrComment(
          ctx: ctx,
          config: config,
          head: _head,
          base: _head,
          changes: {'ds_button': ComponentChange.modified},
          report: _report,
          verdict: evaluateGate(
            diff: config.diff,
            summary: DiffSummary.fromReport(_report),
            approved: false,
          ),
          links: StudioLinks(
            siteUrl: 'https://cdn.example.com/ds',
            ctx: ctx,
            changedIds: const ['ds_button'],
          ),
          axes: axes,
          details: details,
        );

    test('explain off leaves the comment byte-identical', () {
      final empty = ExplainResult(
        sha: 'head1',
        baseSha: 'base1',
        evidence: EvidenceSources.imports,
        components: const [],
      );
      expect(buildExplainDetails(null), isNull);
      expect(buildExplainDetails(empty), isNull);
      expect(
        comment(
          details: [if (buildExplainDetails(null) case final details?) details],
        ),
        comment(details: const []),
      );
      expect(
        comment(
          details: [
            if (buildExplainDetails(empty) case final details?) details,
          ],
        ),
        comment(details: const []),
      );
      // Not vacuous: the block changes the comment when it is on.
      expect(
        comment(details: [buildExplainDetails(_explain())!]),
        isNot(comment(details: const [])),
      );
    });

    test('explain on adds its block and the axis to the state only', () {
      final result = _explain();
      final axes = const ReviewAxes(
        visual: ReviewAxis(enabled: true),
      ).copyWith(explain: result.reviewAxis());
      final md = comment(details: [buildExplainDetails(result)!], axes: axes);
      expect(md, contains('<summary>O que mudou no código (2 componentes)'));
      final state = CommentState.parse(md)!;
      expect(state.axes!.explain!.toJson(), {
        'enabled': true,
        'mode': 'deterministic',
        'components': 2,
      });
      // The full explanation lives in explain.json, never in the state.
      final stateLine =
          md.split('\n').firstWhere((l) => l.startsWith('<!-- morphix-state'));
      expect(stateLine, isNot(contains('DsRadius')));
      expect(md.length, lessThan(maxCommentLength));
    });
  });
}
