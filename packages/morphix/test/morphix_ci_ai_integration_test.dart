import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ai/narrate.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_explain.dart';
import 'package:morphix/src/ci/ci_process.dart';
import 'package:morphix/src/ci/ci_report.dart';
import 'package:morphix/src/ci/ci_review.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';

MorphixCiConfig _parse(String yaml) =>
    MorphixCiConfig.fromYaml(yaml, rootDir: '/repo');

Matcher _configInvalid(String key, {String? without}) => throwsA(
      isA<MorphixCiError>()
          .having((e) => e.code, 'code', MorphixCiCode.configInvalid)
          .having((e) => e.message, 'message', contains(key))
          .having(
            (e) => e.message,
            'message without the value',
            without == null ? anything : isNot(contains(without)),
          ),
    );

const _prDiff = r'''
diff --git a/lib/src/ds_button.dart b/lib/src/ds_button.dart
index 1111111..2222222 100644
--- a/lib/src/ds_button.dart
+++ b/lib/src/ds_button.dart
@@ -38,6 +38,6 @@ class DsButton extends StatelessWidget {
     return Container(
-      padding: EdgeInsets.all(8),
-      color: Color(0xFF2196F3),
+      padding: EdgeInsets.symmetric(horizontal: 12),
+      color: Color(0xFF4CAF50),
       child: child,
     );
diff --git a/lib/src/ds_card.dart b/lib/src/ds_card.dart
--- a/lib/src/ds_card.dart
+++ b/lib/src/ds_card.dart
@@ -1,4 +1,5 @@
-/// Old doc.
+/// New doc.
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

ExplainResult _explain() {
  final files = parseUnifiedDiff(_prDiff);
  return explainChanges(
    sha: 'head1',
    baseSha: 'base1',
    changes: {
      'ds_button': ComponentChange.modified,
      'ds_card': ComponentChange.modified,
    },
    head: _head,
    base: _head,
    report: _report,
    changedFiles: [for (final f in files) f.path],
    loadDiffs: (paths) => [
      for (final f in files)
        if (paths.contains(f.path)) f,
    ],
    readFile: (_) => null,
  );
}

const _evil = r'Padding | <script>alert(1)</script> @alguem';

AiExplainResult _aiResult() => const AiExplainResult(
      provider: 'anthropic',
      model: 'claude-test-1',
      narrations: {
        'ds_button': AiNarration(
          component: 'ds_button',
          headline: _evil,
          causes: [
            AiCause(
              file: 'lib/src/ds_button.dart',
              line: 41,
              before: 'EdgeInsets.all(8)',
              after: 'EdgeInsets.symmetric(horizontal: 12)',
            ),
          ],
          affects: ['primary'],
          note: 'Looks intentional | see @alguem',
        ),
      },
      discarded: {'ds_card': 'citation not found'},
      inputTokens: 1234,
      outputTokens: 567,
    );

void main() {
  group('ai config', () {
    void expectDefaults(AiConfig ai) {
      expect(ai.mode, AiModes.onDemand);
      expect(ai.provider, AiProviders.anthropic);
      expect(ai.model, '');
      expect(ai.apiKeyEnv, 'MORPHIX_AI_KEY');
      expect(ai.baseUrl, '');
      expect(ai.language, 'pt-BR');
      expect(ai.images, isFalse);
      expect(ai.maxComponents, 8);
      expect(ai.maxInputTokens, 40000);
      expect(ai.minDiffPercent, 0.5);
      expect(ai.includePrDescription, isTrue);
      expect(ai.redact, defaultAiRedact);
      expect(ai.effort, '');
      expect(ai.narrates, isFalse);
      expect(ai.narratesOnEveryPr, isFalse);
    }

    test('defaults without the ai block', () {
      expectDefaults(_parse('title: X\n').ai);
    });

    test('defaults with ai.enabled and none of the new keys', () {
      final ai = _parse('ai:\n  enabled: true\n').ai;
      expect(ai.enabled, isTrue);
      expectDefaults(ai);
    });

    test('model turns narration on; every PR only with mode auto', () {
      final onDemand = _parse(
        'ai:\n  enabled: true\n  model: claude-x\n',
      ).ai;
      expect(onDemand.narrates, isTrue);
      expect(onDemand.narratesOnEveryPr, isFalse);
      final auto = _parse(
        'ai:\n  enabled: true\n  model: claude-x\n  mode: auto\n',
      ).ai;
      expect(auto.narrates, isTrue);
      expect(auto.narratesOnEveryPr, isTrue);
      final noModel = _parse('ai:\n  enabled: true\n  mode: auto\n').ai;
      expect(noModel.narrates, isFalse);
      expect(noModel.narratesOnEveryPr, isFalse);
    });

    test('a local http base_url is accepted', () {
      final ai = _parse(
        'ai:\n  enabled: true\n  base_url: http://localhost:8080\n',
      ).ai;
      expect(ai.baseUrl, 'http://localhost:8080');
    });

    test('invalid values throw MX-102', () {
      const cases = {
        'mode: always': 'ai.mode',
        'provider: compatible': 'ai.provider',
        'base_url: http://proxy.empresa.com': 'ai.base_url',
        'base_url: https://u:p@x.com': 'ai.base_url',
        'max_components: 0': 'ai.max_components',
        'max_input_tokens: 100': 'ai.max_input_tokens',
        'min_diff_percent: 200': 'ai.min_diff_percent',
        'effort: ultra': 'ai.effort',
        'images: talvez': 'ai.images',
      };
      for (final e in cases.entries) {
        expect(
          () => _parse('ai:\n  enabled: true\n  ${e.key}\n'),
          _configInvalid(e.value),
          reason: e.key,
        );
      }
    });

    test('api_key_env holding a key throws MX-102 without echoing it', () {
      expect(
        () => _parse('ai:\n  enabled: true\n  api_key_env: sk-ant-abc123\n'),
        _configInvalid('ai.api_key_env', without: 'sk-ant-abc123'),
      );
    });
  });

  group('doctor ai check', () {
    MorphixDoctorCheck aiCheck(String yaml, Map<String, String> env) {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_ai_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
      final report = runMorphixDoctor(rootDir: root, environment: env);
      return report.checks.firstWhere((c) => c.id == 'ai');
    }

    test('ok without a model', () {
      final c = aiCheck('ai:\n  enabled: true\n', const {});
      expect(c.severity, MorphixCheckSeverity.ok);
    });

    test('warns with MX-701 when the key variable is missing', () {
      final c = aiCheck(
        'ai:\n  enabled: true\n  model: claude-x\n',
        const {},
      );
      expect(c.severity, MorphixCheckSeverity.warning);
      expect(c.hint, contains('MX-701'));
      expect(c.detail, contains('ausente'));
    });

    test('ok when the variable is present, never showing its value', () {
      const secret = 'sk-ant-super-secret-value';
      final c = aiCheck('ai:\n  enabled: true\n  model: claude-x\n', {
        'MORPHIX_AI_KEY': secret,
      });
      expect(c.severity, MorphixCheckSeverity.ok);
      expect(c.detail, contains('presente'));
      expect(jsonEncode(c.toJson()), isNot(contains(secret)));
    });

    test('honours a custom api_key_env', () {
      final c = aiCheck(
        'ai:\n  enabled: true\n  model: claude-x\n  api_key_env: MY_KEY\n',
        {'MORPHIX_AI_KEY': 'x'},
      );
      expect(c.severity, MorphixCheckSeverity.warning);
      expect(c.hint, contains('MY_KEY'));
    });

    test('images: true warns', () {
      final c = aiCheck(
        'ai:\n  enabled: true\n  model: claude-x\n  images: true\n',
        {'MORPHIX_AI_KEY': 'x'},
      );
      expect(c.severity, MorphixCheckSeverity.warning);
      expect(c.hint, contains('ai.images'));
    });

    test('axes hint keeps the token check wording', () {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_ai_');
      addTearDown(() => root.deleteSync(recursive: true));
      File(
        '${root.path}/morphix.yaml',
      ).writeAsStringSync('ai:\n  enabled: true\n');
      final axes = runMorphixDoctor(
        rootDir: root,
        environment: const {},
      ).checks.firstWhere((c) => c.id == 'axes');
      expect(axes.hint, contains('checagem de tokens ligada'));
    });
  });

  group('without a key nothing changes', () {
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

    String comment(
      ExplainResult? explain, {
      bool slots = true,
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
          aiSummary: slots ? buildAiSummary(explain) : '',
          readingColumn: slots ? buildReadingColumn(explain) : null,
          details: [
            if (buildExplainDetails(explain) case final details?) details
          ],
        );

    test('withAi(null) is the deterministic result', () {
      final result = _explain();
      final same = result.withAi(null);
      expect(same.toJson(), result.toJson());
      expect(same.toJson()['mode'], 'deterministic');
      expect(same.reviewComponents(), result.reviewComponents());
      expect(same.reviewAxis().data, result.reviewAxis().data);
      expect(
        buildExplainDetails(same)!.render(60000),
        buildExplainDetails(result)!.render(60000),
      );
    });

    test('the AI slots are empty', () {
      final result = _explain();
      expect(buildAiSummary(result), '');
      expect(buildReadingColumn(result), isNull);
      expect(buildAiSummary(null), '');
      expect(buildReadingColumn(null), isNull);
    });

    test('the comment is the same with and without the slots', () {
      final result = _explain().withAi(null);
      expect(comment(result), comment(result, slots: false));
      expect(comment(result), isNot(contains('AI reading')));
      expect(comment(result), isNot(contains('Reading')));
    });

    test('an AI call with no valid narration keeps the text', () {
      const none = AiExplainResult(provider: 'anthropic', model: 'm');
      final result = _explain();
      final withNone = result.withAi(none);
      expect(buildAiSummary(withNone), '');
      expect(buildReadingColumn(withNone), isNull);
      expect(withNone.reviewComponents(), result.reviewComponents());
      expect(withNone.reviewAxis().data['mode'], 'deterministic');
    });

    group('with narration', () {
      late ExplainResult plain;
      late ExplainResult ai;

      setUp(() {
        plain = _explain();
        ai = plain.withAi(_aiResult());
      });

      test('explain.json carries mode, provider, model, usage and ai', () {
        final json = ai.toJson();
        expect(json['mode'], 'ai');
        expect(json['provider'], 'anthropic');
        expect(json['model'], 'claude-test-1');
        expect(json['usage'], {'inputTokens': 1234, 'outputTokens': 567});
        final block = json['ai']! as Map;
        expect(block['narrated'], 1);
        expect(block['discarded'], {'ds_card': 'citation not found'});
      });

      test('the narrated component takes the narration', () {
        final before =
            (plain.toJson()['components']! as Map)['ds_button'] as Map;
        final after = (ai.toJson()['components']! as Map)['ds_button'] as Map;
        expect(after['headline'], _evil);
        expect(after['causes'], [
          {
            'file': 'lib/src/ds_button.dart',
            'line': 41,
            'before': 'EdgeInsets.all(8)',
            'after': 'EdgeInsets.symmetric(horizontal: 12)',
          },
        ]);
        expect(after['affects'], ['primary']);
        expect(after['note'], 'Looks intentional | see @alguem');
        expect(after['narration'], 'ai');
        expect(
          (after['deterministic']! as Map)['headline'],
          before['headline'],
        );
        expect(after['verdict'], before['verdict']);
        expect(after['confidence'], before['confidence']);
      });

      test('the discarded component stays deterministic', () {
        final before = (plain.toJson()['components']! as Map)['ds_card'];
        final after = (ai.toJson()['components']! as Map)['ds_card'];
        expect(after, before);
      });

      test('morphix-review.json changes only the headline', () {
        final before = plain.reviewComponents();
        final after = ai.reviewComponents();
        expect(after['ds_card'], before['ds_card']);
        expect(after['ds_button']!['headline'], _evil);
        expect(
          {...after['ds_button']!}..remove('headline'),
          {...before['ds_button']!}..remove('headline'),
        );
        expect(ai.reviewAxis().data['mode'], 'ai');
      });

      test('the comment shows the reading, the footer and the column', () {
        final axes = const ReviewAxes(
          visual: ReviewAxis(enabled: true),
        ).copyWith(explain: ai.reviewAxis());
        final md = comment(ai, axes: axes);
        final block = buildExplainDetails(ai)!.render(60000);
        expect(block, contains('- Análise de IA: '));
        expect(block, contains('claude-test-1'));
        expect(block, contains('1234 tokens de entrada / 567 de saída'));
        expect(block, contains('MX-703'));
        expect(md, contains('**Análise de IA** (sugestão'));
        expect(md, contains('| Leitura |'));
        expect(CommentState.parse(md)!.axes!.explain!.data['mode'], 'ai');
        expect(md, isNot(comment(plain)));
      });

      test('narration text is escaped and mentions nobody', () {
        final md = comment(ai);
        final block = buildExplainDetails(ai)!.render(60000);
        for (final text in [md, block]) {
          expect(text, isNot(contains('<script>')));
          expect(text, isNot(contains('@alguem')));
          expect(text, contains(r'\|'));
          expect(text, contains(r'\<script\>'));
        }
        final column = buildReadingColumn(ai)!['ds_button']!;
        expect(column, isNot(contains('<script>')));
        expect(column, isNot(contains('@alguem')));
        // A `|` in the cell would add a column to the table.
        expect(column.replaceAll(r'\|', ''), isNot(contains('|')));
      });
    });
  });

  group('/morphix explain safety', () {
    final source = File('lib/src/ci/ci_command.dart').readAsStringSync();

    test('the command never builds, checks out or runs PR code', () {
      final start = source.indexOf('Future<bool> _explainCommand(');
      final end = source.indexOf('/// Handles `/morphix approve`');
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      final body = source.substring(start, end);
      for (final forbidden in [
        'buildCatalogWeb',
        '_buildHead',
        'runStreaming',
        'prepareCatalog',
        'Process.',
        'worktree',
        'checkout',
      ]) {
        expect(body, isNot(contains(forbidden)), reason: forbidden);
      }
    });

    test('_regate tries _explainCommand before _approveCommand', () {
      final start = source.indexOf('Future<int> _regate()');
      expect(start, greaterThan(0));
      final body = source.substring(start);
      final explain = body.indexOf('_explainCommand(');
      final approve = body.indexOf('_approveCommand(');
      expect(explain, greaterThan(0));
      expect(approve, greaterThan(explain));
    });
  });

  group('provider key hidden from child processes', () {
    test('hideFromChildProcesses blanks the variable', () {
      hideFromChildProcesses('MORPHIX_AI_KEY');
      final seen = runCapture(
        'sh',
        ['-c', r'printf %s "$MORPHIX_AI_KEY"'],
        environment: {'MORPHIX_AI_KEY': 'segredo'},
      );
      expect(seen, '');
    }, skip: Platform.isWindows);
  });
}
