import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/a11y/a11y_rules.dart';
import 'package:morphix/src/a11y/a11y_runner.dart';
import 'package:morphix/src/ci/ci_a11y.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_report.dart';
import 'package:morphix/src/ci/ci_review.dart';

A11yConfig _config(String yaml) =>
    MorphixCiConfig.fromYaml(yaml, rootDir: '/repo').a11y;

Matcher _throwsCode(MorphixCiCode code) =>
    throwsA(isA<MorphixCiError>().having((e) => e.code, 'code', code));

Map<String, Object?> _node(
  String label, {
  double top = 100,
  double width = 120,
  double height = 48,
  List<String> flags = const ['button'],
}) =>
    {
      'label': label,
      'flags': flags,
      'actions': ['tap'],
      'rect': [0, top, width, height],
    };

A11yResult _result(
  Map<String, List<Map<String, Object?>>> stories, {
  double scale = 1,
}) =>
    A11yResult.fromTestJson({
      'schemaVersion': 1,
      'stories': [
        for (final e in stories.entries)
          {
            'component': e.key.split('/').first,
            'story': e.key.split('/').last,
            'textScale': scale,
            'nodes': e.value,
          },
      ],
    });

void main() {
  group('a11y config', () {
    test('is off by default', () {
      expect(_config('title: x').enabled, isFalse);
      expect(_config('title: x').gate, A11yGates.warn);
      expect(_config('title: x').scope, A11yScopes.changed);
    });

    test('reads enabled, gate and scope', () {
      final c = _config('a11y:\n  enabled: true\n  gate: block\n  scope: all');
      expect(c.enabled, isTrue);
      expect(c.blocks, isTrue);
      expect(c.scope, A11yScopes.all);
    });

    test('rejects an unknown gate or scope', () {
      expect(
        () => _config('a11y:\n  enabled: true\n  gate: stop'),
        _throwsCode(MorphixCiCode.configInvalid),
      );
      expect(
        () => _config('a11y:\n  enabled: true\n  scope: some'),
        _throwsCode(MorphixCiCode.configInvalid),
      );
    });
  });

  group('a11yTargets', () {
    test('changed components that exist in the Head, or null for all', () {
      const changed = A11yConfig(enabled: true);
      expect(
        a11yTargets(
          a11y: changed,
          changed: ['b', 'a', 'gone'],
          headIds: {'a', 'b'},
        ),
        ['a', 'b'],
      );
      expect(
        a11yTargets(
          a11y: const A11yConfig(enabled: true, scope: A11yScopes.all),
          changed: ['a'],
          headIds: {'a'},
        ),
        isNull,
      );
    });
  });

  group('compareA11y', () {
    final clean = _result({
      'ds_button/primary': [_node('Pagar')],
    });

    test('without a Base nothing is new and the axis never blocks', () {
      final head = _result({
        'ds_button/primary': [_node('')],
      });
      final cmp = compareA11y(head, null);
      expect(cmp.baseAvailable, isFalse);
      expect(cmp.findings, 1);
      expect(cmp.newFindings, 0);
      final axis = a11yReviewAxis(cmp, const A11yConfig(gate: A11yGates.block));
      expect(axis.count(A11yAxisKeys.blocking), 0);
      expect(
        buildA11yNote(cmp, const A11yConfig(enabled: true)),
        contains('MX-903'),
      );
      expect(cmp.byComponent.keys, ['ds_button']);
    });

    test('a finding that the Base already had is not new', () {
      final bad = _result({
        'ds_button/primary': [_node('')],
      });
      final cmp = compareA11y(bad, bad);
      expect(cmp.findings, 1);
      expect(cmp.newFindings, 0);
      expect(cmp.byComponent, isEmpty);
      expect(buildA11yDetails(cmp), isNull);
      expect(buildA11yNote(cmp, const A11yConfig(enabled: true)), isNull);
    });

    test('a finding the pull request introduces is new and can block', () {
      final head = _result({
        'ds_button/primary': [_node('')],
      });
      final cmp = compareA11y(head, clean);
      expect(cmp.newFindings, 1);
      expect(cmp.readingChanges, 1);
      final axis = a11yReviewAxis(
        cmp,
        const A11yConfig(enabled: true, gate: A11yGates.block),
      );
      expect(axis.count(A11yAxisKeys.blocking), 1);
      expect(axis.count(A11yAxisKeys.newFindings), 1);
      expect(
        buildA11yNote(
          cmp,
          const A11yConfig(enabled: true, gate: A11yGates.block),
        ),
        startsWith('⛔ Acessibilidade (VoiceOver): 1 novo problema'),
      );
    });

    test('warn reports the new finding without blocking', () {
      final head = _result({
        'ds_button/primary': [_node('')],
      });
      final cmp = compareA11y(head, clean);
      final axis = a11yReviewAxis(cmp, const A11yConfig(enabled: true));
      expect(axis.count(A11yAxisKeys.blocking), 0);
      expect(
        buildA11yNote(cmp, const A11yConfig(enabled: true)),
        startsWith('⚠️ Acessibilidade (VoiceOver)'),
      );
    });

    test('moving an element does not make its old finding new', () {
      final base = _result({
        'c/s': [_node('Pagar'), _node('', top: 200)],
      });
      final head = _result({
        'c/s': [
          _node('Pagar'),
          _node('Topo', top: 10, flags: ['header']),
          _node('', top: 200),
        ],
      });
      final cmp = compareA11y(head, base);
      final fresh = [
        for (final s in cmp.stories) ...s.newFindings.map((f) => f.kind),
      ];
      expect(fresh, isNot(contains(A11yKinds.missingLabel)));
    });

    test('a changed reading lists the removed and added lines', () {
      final head = _result({
        'ds_button/primary': [_node('Continuar')],
      });
      final cmp = compareA11y(head, clean);
      final s = cmp.stories.single;
      expect(s.removedLines, ['Pagar, botão']);
      expect(s.addedLines, ['Continuar, botão']);
      expect(cmp.newFindings, 0);
      expect(cmp.readingChanges, 1);
    });

    test('a story the Base lacks counts every finding as new', () {
      final head = _result({
        'ds_card/new': [_node('')],
      });
      final cmp = compareA11y(head, clean);
      expect(cmp.newFindings, 1);
      expect(cmp.stories.single.readingChanged, isFalse);
    });

    test('a story that did not render is left out', () {
      final head = A11yResult.fromTestJson({
        'stories': [
          {
            'component': 'c',
            'story': 's',
            'textScale': 1.0,
            'error': 'boom',
            'nodes': <Object>[],
          },
        ],
      });
      expect(compareA11y(head, clean).stories, isEmpty);
    });

    test('counts fixed findings', () {
      final base = _result({
        'c/s': [_node('')],
      });
      final head = _result({
        'c/s': [_node('Pagar')],
      });
      expect(compareA11y(head, base).stories.single.fixedFindings, 1);
    });
  });

  group('review and gate', () {
    ReviewAxes axes(int blocking) => ReviewAxes(
          a11y: ReviewAxis(
            enabled: true,
            data: {A11yAxisKeys.blocking: blocking, A11yAxisKeys.components: 1},
          ),
        );
    const diff = DiffConfig();

    test('blocking new findings block with MX-902', () {
      final v = evaluateGate(
        diff: diff,
        summary: null,
        approved: false,
        axes: axes(2),
      );
      expect(v.state, GateState.blocked);
      expect(v.title, startsWith('MX-902'));
    });

    test('the approval accepts them', () {
      final v = evaluateGate(
        diff: diff,
        summary: null,
        approved: true,
        axes: axes(2),
      );
      expect(v.state, GateState.approved);
    });

    test('no blocking findings leave the visual verdict alone', () {
      final alone = evaluateGate(diff: diff, summary: null, approved: false);
      final withAxis = evaluateGate(
        diff: diff,
        summary: null,
        approved: false,
        axes: axes(0),
      );
      expect(withAxis.state, alone.state);
    });

    test('the axis round-trips through the review JSON', () {
      final cmp = compareA11y(
        _result({
          'c/s': [_node('')],
        }),
        _result({
          'c/s': [_node('Pagar')],
        }),
      );
      var review = const MorphixReview(sha: 'a', baseSha: 'b');
      review = review.withAxis(
        'a11y',
        a11yReviewAxis(cmp, const A11yConfig(enabled: true)),
        components: a11yReviewComponents(cmp),
      );
      final back = MorphixReview.fromJson(review.toJson());
      expect(back.axes.a11y!.enabled, isTrue);
      expect(back.axes.a11y!.count(A11yAxisKeys.newFindings), 1);
      expect(back.components['c']!.a11y!['newFindings'], 1);
      expect(back.axes.hasExtraAxes, isTrue);
    });

    test('an off axis leaves the review JSON as it was', () {
      expect(
        const MorphixReview(sha: 'a', baseSha: 'b').toJson()['axes'],
        isNot(contains('a11y')),
      );
    });
  });

  group('comment details', () {
    test('a table of new problems and a diff of the reading', () {
      final cmp = compareA11y(
        _result({
          'ds_button/primary': [_node('')],
        }),
        _result({
          'ds_button/primary': [_node('Pagar')],
        }),
      );
      final details = buildA11yDetails(
        cmp,
        titles: {'ds_button': 'Ds Button'},
      )!;
      expect(details.block, CommentBlock.a11y);
      expect(details.summary,
          'Acessibilidade (VoiceOver) (1 novo, 1 alteração de leitura)');
      final body = details.render(5000);
      expect(body, contains('| **Ds Button** | primary | missing_label:'));
      expect(body, contains('```diff'));
      expect(body, contains('- Pagar, botão'));
      expect(body, contains('+ botão'));
    });

    test('the same problem in many stories and scales is listed once', () {
      Map<String, List<Map<String, Object?>>> stories(String label) => {
            'ds_button/primary': [_node(label)],
            'ds_button/secondary': [_node(label)],
            'ds_button/danger': [_node(label)],
            'ds_button/loading': [_node(label)],
            'ds_button/disabled': [_node(label)],
          };
      final head = A11yResult.fromTestJson({
        'stories': [
          for (final scale in [1.0, 2.0])
            for (final e in stories('Botão Pagar').entries)
              {
                'component': 'ds_button',
                'story': e.key.split('/').last,
                'textScale': scale,
                'nodes': e.value,
              },
        ],
      });
      final base = A11yResult.fromTestJson({
        'stories': [
          for (final scale in [1.0, 2.0])
            for (final e in stories('Pagar').entries)
              {
                'component': 'ds_button',
                'story': e.key.split('/').last,
                'textScale': scale,
                'nodes': e.value,
              },
        ],
      });
      final cmp = compareA11y(head, base);
      // 10 story readings, one problem and one reading change.
      expect(cmp.newFindings, 10);
      expect(groupA11yProblems(cmp), hasLength(1));
      expect(groupA11yProblems(cmp).single.stories, hasLength(5));
      expect(groupA11yReadingChanges(cmp), hasLength(1));
      final details = buildA11yDetails(cmp)!;
      expect(details.summary,
          'Acessibilidade (VoiceOver) (1 novo, 1 alteração de leitura)');
      final body = details.render(5000);
      expect(body, contains('primary, secondary, danger +2'));
      expect('redundant_role'.allMatches(body), hasLength(1));
      expect(
        buildA11yNote(cmp, const A11yConfig(enabled: true)),
        startsWith(
            '⚠️ Acessibilidade (VoiceOver): 1 novo problema em 1 componente'),
      );
    });

    test('numbers in messages are rounded', () {
      final node = {
        'label': 'Fechar',
        'flags': ['button'],
        'actions': ['tap'],
        'rect': [0, 0, 162.9000015258789, 38.0],
      };
      final head = _result({
        'c/s': [node],
      });
      final msg = head.stories.single.findings.single.message;
      expect(msg, contains('162.9x38'));
    });

    test('labels from the code cannot break the table or the fence', () {
      final cmp = compareA11y(
        _result({
          'c/s': [_node('a|b`c\n```<x>')],
        }),
        _result({
          'c/s': [_node('ok')],
        }),
      );
      final body = buildA11yDetails(cmp)!.render(5000);
      expect(body, isNot(contains('```<x>')));
    });

    test('a block that does not fit says how many are left', () {
      final stories = {
        for (var i = 0; i < 30; i++) 'c$i/s': [_node('')],
      };
      final base = {
        for (var i = 0; i < 30; i++) 'c$i/s': [_node('ok')],
      };
      final details = buildA11yDetails(
        compareA11y(_result(stories), _result(base)),
      )!;
      final body = details.render(600);
      expect(body.length, lessThan(800));
      expect(body, contains('veja com `dart run morphix a11y`'));
    });
  });
}
