import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/ci/ci_config.dart';
import 'package:morphix/src/ci/ci_context.dart';
import 'package:morphix/src/ci/ci_diff.dart';
import 'package:morphix/src/ci/ci_errors.dart';
import 'package:morphix/src/ci/ci_fuzz.dart';
import 'package:morphix/src/ci/ci_report.dart';
import 'package:morphix/src/ci/ci_review.dart';
import 'package:morphix/src/generator/morphix_doctor.dart';
import 'package:morphix/src/generator/morphix_generator.dart';
import 'package:morphix/src/generator/morphix_hidden_catalog.dart';

FuzzConfig _config(String yaml) =>
    MorphixCiConfig.fromYaml(yaml, rootDir: '/repo').fuzz;

Matcher _throwsCode(MorphixCiCode code) =>
    throwsA(isA<MorphixCiError>().having((e) => e.code, 'code', code));

Map<String, Object?> _case(
  String label, {
  num width = 320,
  num textScale = 2,
  Map<String, Object?> knobs = const {},
}) =>
    {'label': label, 'width': width, 'textScale': textScale, 'knobs': knobs};

Map<String, Object?> _problem(
  String kind,
  String message, {
  String location = '',
  Map<String, Object?>? caseJson,
}) =>
    {
      'kind': kind,
      'message': message,
      'location': location,
      'case': caseJson ?? _case('default'),
    };

Map<String, Object?> _storyJson(
  String component,
  String story,
  List<Map<String, Object?>> problems, {
  int cases = 4,
}) =>
    {
      'component': component,
      'story': story,
      'cases': cases,
      'problems': problems,
    };

FuzzFinding _finding(
  String kind,
  String message, {
  String location = '',
  int cases = 1,
  Map<String, Object?>? example,
}) =>
    FuzzFinding(
      kind: kind,
      message: message,
      location: location,
      cases: cases,
      example: example ?? _case('long text'),
    );

FuzzStory _story(String component, String story, List<FuzzFinding> findings) =>
    FuzzStory(component: component, story: story, cases: 4, findings: findings);

void main() {
  group('FuzzConfig', () {
    test('defaults when morphix.yaml has no fuzz block', () {
      final fuzz = _config('title: X\n');
      expect(fuzz.enabled, isFalse);
      expect(fuzz.gate, FuzzGates.warn);
      expect(fuzz.scope, FuzzScopes.changed);
      expect(fuzz.maxStories, 30);
      expect(fuzz.maxCases, 12);
      expect(fuzz.timeoutSeconds, 300);
      expect(fuzz.textScale, 2.0);
      expect(fuzz.narrowWidth, 320);
      expect(fuzz.longTextLength, 160);
      expect(fuzz.kinds, FuzzKinds.all);
      expect(fuzz.blocks, isFalse);
    });

    test('reads every key', () {
      final fuzz = _config('''
fuzz:
  enabled: true
  gate: block
  scope: all
  max_stories: 50
  max_cases: 20
  timeout_seconds: 600
  text_scale: 3.5
  narrow_width: 280
  long_text_length: 400
  kinds: [overflow, exception]
''');
      expect(fuzz.enabled, isTrue);
      expect(fuzz.gate, FuzzGates.block);
      expect(fuzz.blocks, isTrue);
      expect(fuzz.scope, FuzzScopes.all);
      expect(fuzz.maxStories, 50);
      expect(fuzz.maxCases, 20);
      expect(fuzz.timeoutSeconds, 600);
      expect(fuzz.textScale, 3.5);
      expect(fuzz.narrowWidth, 280);
      expect(fuzz.longTextLength, 400);
      expect(fuzz.kinds, [FuzzKinds.overflow, FuzzKinds.exception]);
    });

    test('rejects invalid values with MX-102', () {
      for (final yaml in [
        'fuzz:\n  gate: x\n',
        'fuzz:\n  scope: x\n',
        'fuzz:\n  max_stories: 0\n',
        'fuzz:\n  max_cases: abc\n',
        'fuzz:\n  timeout_seconds: 5\n',
        'fuzz:\n  text_scale: 1\n',
        'fuzz:\n  narrow_width: 10\n',
        'fuzz:\n  long_text_length: 5\n',
        'fuzz:\n  kinds: [foo]\n',
        'fuzz: 3\n',
      ]) {
        expect(
          () => _config(yaml),
          _throwsCode(MorphixCiCode.configInvalid),
          reason: yaml,
        );
      }
    });
  });

  group('FuzzResult.fromTestJson', () {
    test('groups problems that differ only in numbers', () {
      final result = FuzzResult.fromTestJson({
        'done': true,
        'stories': [
          _storyJson('button', 'default', [
            _problem(
              FuzzKinds.overflow,
              'A RenderFlex overflowed by 12.0 pixels on the right.',
              location: 'file:///repo/lib/x.dart:41',
              caseJson: _case('first'),
            ),
            _problem(
              FuzzKinds.overflow,
              'A RenderFlex overflowed by 48.5 pixels on the right.',
              location: 'file:///repo/lib/x.dart:41',
              caseJson: _case('second'),
            ),
          ]),
        ],
      }, rootDir: '/repo');
      final finding = result.stories.single.findings.single;
      expect(finding.cases, 2);
      expect(finding.message, contains('12.0'));
      expect(finding.example['label'], 'first');
      expect(finding.location, 'lib/x.dart:41');
      expect(result.findings, 1);
    });

    test('keeps problems with another kind or location apart', () {
      final result = FuzzResult.fromTestJson({
        'done': true,
        'stories': [
          _storyJson('button', 'default', [
            _problem(FuzzKinds.overflow, 'overflowed by 1 pixels'),
            _problem(FuzzKinds.layout, 'overflowed by 1 pixels'),
            _problem(
              FuzzKinds.overflow,
              'overflowed by 1 pixels',
              location: 'lib/y.dart:1',
            ),
          ]),
        ],
      });
      expect(result.stories.single.findings, hasLength(3));
    });

    test('drops kinds outside the configured ones', () {
      final result = FuzzResult.fromTestJson(
        {
          'done': true,
          'stories': [
            _storyJson('button', 'default', [
              _problem(FuzzKinds.overflow, 'overflowed by 1 pixels'),
              _problem(FuzzKinds.exception, 'Bad state'),
            ]),
          ],
        },
        kinds: const [FuzzKinds.exception],
      );
      final findings = result.stories.single.findings;
      expect(findings.single.kind, FuzzKinds.exception);
    });

    test('turns file:// locations under the root into relative paths', () {
      final result = FuzzResult.fromTestJson({
        'done': true,
        'stories': [
          _storyJson('button', 'default', [
            _problem(
              FuzzKinds.overflow,
              'overflowed',
              location: 'file:///root/lib/x.dart:41',
            ),
          ]),
        ],
      }, rootDir: '/root');
      expect(result.stories.single.findings.single.location, 'lib/x.dart:41');
    });

    test('done: false is truncated; done: true is not', () {
      final partial = FuzzResult.fromTestJson({
        'done': false,
        'stories': const [],
      });
      expect(partial.done, isFalse);
      expect(partial.truncated, isTrue);
      final whole = FuzzResult.fromTestJson({
        'done': true,
        'stories': const [],
      });
      expect(whole.truncated, isFalse);
      final limited = FuzzResult.fromTestJson({
        'done': true,
        'truncated': true,
        'stories': const [],
      });
      expect(limited.truncated, isTrue);
    });

    test('JSON without stories is an empty result', () {
      final result = FuzzResult.fromTestJson({'done': true});
      expect(result.stories, isEmpty);
      expect(result.findings, 0);
      expect(result.byComponent, isEmpty);
    });

    test('reads the counters and the story fields', () {
      final result = FuzzResult.fromTestJson({
        'done': true,
        'storiesRun': 3,
        'casesRun': 17,
        'elapsedMs': 1200,
        'stories': [
          {
            'component': 'button',
            'story': 'default',
            'cases': 9,
            'skippedCases': 2,
            'invalid': 1,
            'problems': const [],
          },
        ],
      });
      expect(result.storiesRun, 3);
      expect(result.casesRun, 17);
      expect(result.elapsedMs, 1200);
      final story = result.stories.single;
      expect(story.cases, 9);
      expect(story.skippedCases, 2);
      expect(story.invalid, 1);
    });
  });

  group('runKnobFuzz', () {
    late Directory catalog;
    setUp(() {
      catalog = Directory.systemTemp.createTempSync('morphix_fuzz_');
      addTearDown(() => catalog.deleteSync(recursive: true));
    });

    File resultFile() => File('${catalog.path}/$knobFuzzResultPath');

    void writeResult(Object json) {
      resultFile()
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(json is String ? json : jsonEncode(json));
    }

    Future<FuzzResult> run(
      Future<void> Function(String, Duration) runTest, {
      FuzzConfig fuzz = const FuzzConfig(timeoutSeconds: 120),
      List<String>? components = const ['button'],
    }) =>
        runKnobFuzz(
          catalogPath: catalog.path,
          fuzz: fuzz,
          diff: const DiffConfig(width: 640),
          components: components,
          rootDir: '/repo',
          runTest: runTest,
        );

    test('writes the input and reads the result', () async {
      Duration? seenTimeout;
      final result = await run((path, timeout) async {
        seenTimeout = timeout;
        expect(path, catalog.path);
        writeResult({
          'done': true,
          'storiesRun': 1,
          'casesRun': 4,
          'stories': [
            _storyJson('button', 'default', [
              _problem(FuzzKinds.overflow, 'overflowed by 3 pixels'),
            ]),
          ],
        });
      }, fuzz: const FuzzConfig(timeoutSeconds: 120, maxStories: 7));
      expect(result.findings, 1);
      expect(result.truncated, isFalse);
      expect(seenTimeout, const Duration(seconds: 180));

      final input = jsonDecode(
        File('${catalog.path}/$knobFuzzInputPath').readAsStringSync(),
      ) as Map;
      expect(input['components'], ['button']);
      expect(input['maxStories'], 7);
      expect(input['deadlineMs'], 120000);
      expect(input['width'], 640);
      expect(input['narrowWidth'], 320);
      expect(input['textScale'], 2.0);
    });

    test('a null target list means every component', () async {
      await run(
        (pathIgnored, timeoutIgnored) async => writeResult({'done': true}),
        components: null,
      );
      final input = jsonDecode(
        File('${catalog.path}/$knobFuzzInputPath').readAsStringSync(),
      ) as Map;
      expect(input.containsKey('components'), isTrue);
      expect(input['components'], isNull);
    });

    test('a failed test that left a partial result returns it', () async {
      final result = await run((pathIgnored, timeoutIgnored) async {
        writeResult({
          'done': false,
          'storiesRun': 1,
          'stories': [
            _storyJson('button', 'default', [
              _problem(FuzzKinds.overflow, 'overflowed by 3 pixels'),
            ]),
          ],
        });
        throw MorphixCiError.of(MorphixCiCode.buildFailed);
      });
      expect(result.truncated, isTrue);
      expect(result.findings, 1);
    });

    test('throws MX-251 when the test wrote no result', () {
      expect(
        run((pathIgnored, timeoutIgnored) async {}),
        _throwsCode(MorphixCiCode.fuzzFailed),
      );
    });

    test('throws MX-251 with the failure detail when the test failed', () {
      expect(
        run(
          (pathIgnored, timeoutIgnored) async => throw MorphixCiError.of(
            MorphixCiCode.buildFailed,
            detail: 'compile error',
          ),
        ),
        throwsA(
          isA<MorphixCiError>()
              .having((e) => e.code, 'code', MorphixCiCode.fuzzFailed)
              .having((e) => e.detail, 'detail', 'compile error'),
        ),
      );
    });

    test('throws MX-251 for an invalid result', () async {
      await expectLater(
        run((pathIgnored, timeoutIgnored) async => writeResult('not json {')),
        _throwsCode(MorphixCiCode.fuzzFailed),
      );
      await expectLater(
        run((pathIgnored, timeoutIgnored) async => writeResult('[1, 2]')),
        _throwsCode(MorphixCiCode.fuzzFailed),
      );
    });

    test('deletes an old result before running', () async {
      writeResult({
        'done': true,
        'stories': [
          _storyJson('old', 'default', [
            _problem(FuzzKinds.overflow, 'overflowed'),
          ]),
        ],
      });
      var existedDuringRun = true;
      await expectLater(
        run((pathIgnored, timeoutIgnored) async {
          existedDuringRun = resultFile().existsSync();
        }),
        _throwsCode(MorphixCiCode.fuzzFailed),
      );
      expect(existedDuringRun, isFalse);
    });
  });

  group('fuzzTargets', () {
    test('scope all is null', () {
      expect(
        fuzzTargets(
          fuzz: const FuzzConfig(scope: FuzzScopes.all),
          changed: const ['a'],
          headIds: const {'a'},
        ),
        isNull,
      );
    });

    test('scope changed keeps the ids that exist in the Head, in order', () {
      expect(
        fuzzTargets(
          fuzz: const FuzzConfig(),
          changed: const ['c', 'removed', 'a', 'b'],
          headIds: const {'a', 'b', 'c'},
        ),
        ['c', 'a', 'b'],
      );
    });
  });

  group('base comparison', () {
    late Directory temp;
    final settings = fuzzSettings(const FuzzConfig(), const DiffConfig());
    final base = FuzzResult(
        storiesRun: 1,
        casesRun: 4,
        stories: [
          _story('button', 'default', [
            _finding(FuzzKinds.overflow, 'overflowed by 12 pixels',
                location: 'lib/button.dart:12'),
          ])
        ],
        settings: fuzzSettings(const FuzzConfig(), const DiffConfig()));
    final head = FuzzResult(stories: [
      _story('button', 'default', [
        _finding(FuzzKinds.overflow, 'overflowed by 20 pixels',
            location: 'lib/button.dart:40'),
        _finding(FuzzKinds.layout, 'unbounded height'),
      ])
    ]);
    setUp(() {
      temp = Directory.systemTemp.createTempSync('fuzz-base');
    });
    tearDown(() {
      temp.deleteSync(recursive: true);
    });
    test('publishes full base and counts only new findings', () {
      final file =
          writeFuzzReport(temp.path, base, fullCoverage: true, sha: 'abc');
      final result = compareFuzz(head, settings, file, baseSha: 'abc');
      expect(result.comparison, 'available');
      expect(result.stories.single.findings.map((f) => f.status),
          ['existing', 'new']);
      final axis =
          fuzzReviewAxis(result, const FuzzConfig(gate: FuzzGates.block));
      expect(axis.count(FuzzAxisKeys.findings), 2);
      expect(axis.count('newFindings'), 1);
      expect(axis.data['comparison'], 'available');
      expect(fuzzReviewComponents(result)['button']!['findings'], 2);
      expect(buildFuzzNote(result, const FuzzConfig()),
          contains('1 novo(s), 1 preexistente(s)'));
      expect(axis.count(FuzzAxisKeys.blocking), 1);
    });
    test('missing, legacy, stale and incompatible base are unknown', () {
      final file =
          writeFuzzReport(temp.path, base, fullCoverage: true, sha: 'abc');
      final legacy = File('${temp.path}/legacy.json')
        ..writeAsStringSync(jsonEncode(base.toJson()));
      for (final result in [
        compareFuzz(head, settings, null, baseSha: 'abc'),
        compareFuzz(head, settings, legacy, baseSha: 'abc'),
        compareFuzz(head, settings, file, baseSha: 'stale'),
        compareFuzz(head, {...settings, 'width': 1}, file, baseSha: 'abc'),
      ]) {
        expect(result.comparison, 'unavailable');
        expect(
            result.stories.single.findings.every((f) => f.status == 'unknown'),
            isTrue);
        expect(
            fuzzReviewAxis(result, const FuzzConfig(gate: FuzzGates.block))
                .count(FuzzAxisKeys.blocking),
            0);
        expect(buildFuzzNote(result, const FuzzConfig()),
            contains('indisponível'));
      }
    });
    test('inconsistent and negative counts are unavailable', () {
      final file =
          writeFuzzReport(temp.path, base, fullCoverage: true, sha: 'abc');
      final report =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      for (final change in [
        {'storiesRun': 2},
        {'casesRun': -1},
        {'components': <String, dynamic>{}},
      ]) {
        file.writeAsStringSync(jsonEncode({...report, ...change}));
        final result = compareFuzz(head, settings, file, baseSha: 'abc');
        expect(result.comparison, 'unavailable');
        expect(
            fuzzReviewAxis(result, const FuzzConfig(gate: FuzzGates.block))
                .count(FuzzAxisKeys.blocking),
            0);
      }
    });
    test('partial base never labels findings new', () {
      final file = writeFuzzReport(
          temp.path,
          FuzzResult(
              stories: base.stories,
              storiesRun: 1,
              casesRun: 4,
              settings: settings,
              truncated: true),
          fullCoverage: true,
          sha: 'abc');
      final result = compareFuzz(head, settings, file, baseSha: 'abc');
      expect(result.comparison, 'partial');
      expect(result.stories.single.findings.every((f) => f.status == 'unknown'),
          isTrue);
      expect(
          fuzzReviewAxis(result, const FuzzConfig(gate: FuzzGates.block))
              .count(FuzzAxisKeys.blocking),
          0);
      expect(buildFuzzNote(result, const FuzzConfig()), contains('parcial'));
    });
  });

  group('review axis', () {
    final result = FuzzResult(
      storiesRun: 2,
      casesRun: 8,
      stories: [
        _story('button', 'default', [
          _finding(FuzzKinds.exception, 'Bad state'),
          _finding(FuzzKinds.overflow, 'overflowed by 1 pixels'),
          _finding(FuzzKinds.layout, 'unbounded height'),
        ]),
        _story('card', 'default', [
          _finding(FuzzKinds.overflow, 'overflowed by 9 pixels'),
        ]),
        _story('clean', 'default', const []),
      ],
    );

    test('a failed fuzz is enabled and failed', () {
      final axis = fuzzReviewAxis(null, const FuzzConfig());
      expect(axis.enabled, isTrue);
      expect(axis.data, {'failed': true});
    });

    test('warn never blocks', () {
      final axis = fuzzReviewAxis(result, const FuzzConfig());
      expect(axis.enabled, isTrue);
      expect(axis.count(FuzzAxisKeys.blocking), 0);
      expect(axis.count(FuzzAxisKeys.findings), 4);
      expect(axis.count(FuzzAxisKeys.components), 2);
    });

    test('block blocks every finding', () {
      final axis = fuzzReviewAxis(
        result,
        const FuzzConfig(gate: FuzzGates.block),
      );
      expect(axis.count(FuzzAxisKeys.blocking), 4);
    });

    test('counts per kind and the run counters', () {
      final axis = fuzzReviewAxis(result, const FuzzConfig());
      expect(axis.count(FuzzKinds.overflow), 2);
      expect(axis.count(FuzzKinds.layout), 1);
      expect(axis.count(FuzzKinds.exception), 1);
      expect(axis.count('storiesRun'), 2);
      expect(axis.count('casesRun'), 8);
      expect(axis.data[FuzzAxisKeys.truncated], isFalse);
    });

    test('components carry only the ones with findings', () {
      final comps = fuzzReviewComponents(result);
      expect(comps.keys, ['button', 'card']);
      expect(comps['button']!['findings'], 3);
      expect(comps['button']!['kinds'], [
        FuzzKinds.overflow,
        FuzzKinds.layout,
        FuzzKinds.exception,
      ]);
      expect(comps['card']!['kinds'], [FuzzKinds.overflow]);
      expect(comps['button']!['headline'], startsWith('overflowed by 1'));
    });

    test('the headline is at most 160 characters', () {
      final long = FuzzResult(
        stories: [
          _story('button', 'default', [
            _finding(
              FuzzKinds.overflow,
              'overflowed ${'very ' * 100}long',
              location: 'lib/src/button.dart:3',
            ),
          ]),
        ],
      );
      final headline =
          fuzzReviewComponents(long)['button']!['headline']! as String;
      expect(headline.length, lessThanOrEqualTo(160));
    });
  });

  group('MorphixReview with the fuzz axis', () {
    const review = MorphixReview(
      sha: 'head',
      baseSha: 'base',
      components: {'button': ComponentReview(change: 'modified')},
    );
    final fuzzAxis = fuzzReviewAxis(
      FuzzResult(
        stories: [
          _story('button', 'default', [
            _finding(FuzzKinds.overflow, 'overflowed by 1 pixels'),
          ]),
        ],
      ),
      const FuzzConfig(gate: FuzzGates.block),
    );

    test('without the axis the JSON has no fuzz key', () {
      final json = review.toJson();
      expect((json['axes']! as Map).containsKey('fuzz'), isFalse);
      final button = (json['components']! as Map)['button']! as Map;
      expect(button.containsKey('fuzz'), isFalse);
      expect(button.keys, ['change', 'visual', 'impact', 'explain', 'figma']);
      expect((json['axes']! as Map).keys, [
        'visual',
        'impact',
        'figma',
        'explain',
      ]);
      expect(review.axes.hasExtraAxes, isFalse);
    });

    test('withAxis fuzz writes it and fromJson reads it back', () {
      final withFuzz = review.withAxis(
        'fuzz',
        fuzzAxis,
        components: {
          'button': {
            'findings': 1,
            'kinds': ['overflow'],
            'headline': 'h',
          },
        },
      );
      final json = withFuzz.toJson();
      expect((json['axes']! as Map)['fuzz'], isNotNull);
      final button = (json['components']! as Map)['button']! as Map;
      expect(button['fuzz'], containsPair('findings', 1));

      final read = MorphixReview.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, Object?>,
      );
      expect(read.axes.fuzz!.enabled, isTrue);
      expect(read.axes.fuzz!.count(FuzzAxisKeys.blocking), 1);
      expect(read.components['button']!.fuzz!['headline'], 'h');
      expect(read.components['button']!.change, 'modified');
    });

    test('writeReview and readReview round-trip the axis', () {
      final dir = Directory.systemTemp.createTempSync('morphix_fuzz_review_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = writeReview(dir.path, review.withAxis('fuzz', fuzzAxis));
      final read = readReview(file.path)!;
      expect(read.axes.fuzz!.count(FuzzAxisKeys.findings), 1);
    });

    test('hasExtraAxes is true only with the fuzz enabled', () {
      expect(review.withAxis('fuzz', fuzzAxis).axes.hasExtraAxes, isTrue);
      expect(
        review.withAxis('fuzz', const ReviewAxis()).axes.hasExtraAxes,
        isFalse,
      );
    });

    test('the comment state encodes axes.fuzz and parses it back', () {
      final axes = review.withAxis('fuzz', fuzzAxis).axes;
      final state = CommentState(sha: 'abc', axes: axes);
      final encoded = state.encode();
      expect(encoded, contains('"fuzz"'));
      final parsed = CommentState.parse(encoded)!;
      expect(parsed.axes!.fuzz!.count(FuzzAxisKeys.blocking), 1);
      expect(
        CommentState(sha: 'abc', axes: review.axes).encode(),
        isNot(contains('axes')),
      );
    });
  });

  group('gate', () {
    const diff = DiffConfig();
    const passedSummary = DiffSummary(
      changedComponents: 0,
      changedStories: 0,
      totalStories: 3,
      maxPercent: 0,
    );

    ReviewAxes axes({required int blocking, int findings = 2}) => ReviewAxes(
          fuzz: ReviewAxis(
            enabled: true,
            data: {
              FuzzAxisKeys.blocking: blocking,
              FuzzAxisKeys.findings: findings,
              FuzzAxisKeys.components: 1,
            },
          ),
        );

    test('blocking findings block with MX-252', () {
      final verdict = evaluateGate(
        diff: diff,
        summary: null,
        approved: false,
        axes: axes(blocking: 2),
      );
      expect(verdict.state, GateState.blocked);
      expect(verdict.title, startsWith('MX-252'));
      expect(verdict.ok, isFalse);
    });

    test('new findings do not inherit the total affected component count', () {
      final verdict = evaluateGate(
        diff: diff,
        summary: null,
        approved: false,
        axes: const ReviewAxes(
          fuzz: ReviewAxis(enabled: true, data: {
            'comparison': 'available',
            FuzzAxisKeys.blocking: 1,
            FuzzAxisKeys.components: 3,
          }),
        ),
      );
      expect(verdict.summary, contains('1 novo'));
      expect(verdict.summary, isNot(contains('3 componente')));
    });

    test('the approval accepts them', () {
      final verdict = evaluateGate(
        diff: diff,
        summary: null,
        approved: true,
        axes: axes(blocking: 2),
      );
      expect(verdict.state, GateState.approved);
      expect(verdict.ok, isTrue);
    });

    test('findings without blocking leave the visual verdict alone', () {
      final alone = evaluateGate(
        diff: diff,
        summary: passedSummary,
        approved: false,
      );
      final warned = evaluateGate(
        diff: diff,
        summary: passedSummary,
        approved: false,
        axes: axes(blocking: 0, findings: 5),
      );
      expect(warned.state, alone.state);
      expect(warned.title, alone.title);
      expect(warned.summary, alone.summary);
    });

    test('a blocked fuzz beats a passed visual', () {
      final verdict = evaluateGate(
        diff: diff,
        summary: passedSummary,
        approved: false,
        axes: axes(blocking: 1),
      );
      expect(verdict.state, GateState.blocked);
      expect(verdict.title, startsWith('MX-252'));
    });

    test('a disabled fuzz axis is ignored', () {
      final verdict = evaluateGate(
        diff: diff,
        summary: passedSummary,
        approved: false,
        axes: const ReviewAxes(
          fuzz: ReviewAxis(data: {FuzzAxisKeys.blocking: 3}),
        ),
      );
      expect(verdict.state, GateState.passed);
    });
  });

  group('PR comment', () {
    FuzzResult resultOf(List<FuzzStory> stories, {bool truncated = false}) =>
        FuzzResult(
          stories: stories,
          truncated: truncated,
          storiesRun: 5,
          casesRun: 40,
          elapsedMs: 301000,
        );

    FuzzResult manyComponents(int n) => resultOf([
          for (var i = 0; i < n; i++)
            _story('c$i', 'default', [
              _finding(FuzzKinds.overflow, 'overflowed by $i pixels'),
            ]),
        ]);

    test('buildFuzzNote is null without findings and without cut', () {
      expect(buildFuzzNote(null, const FuzzConfig()), isNull);
      expect(buildFuzzNote(resultOf(const []), const FuzzConfig()), isNull);
    });

    test('buildFuzzNote names up to 3 titles and counts the rest', () {
      final note = buildFuzzNote(
        manyComponents(5),
        const FuzzConfig(),
        titles: {'c0': 'Zero', 'c1': 'One', 'c2': 'Two'},
      )!;
      expect(note, contains('**Zero**'));
      expect(note, contains('**One**'));
      expect(note, contains('**Two**'));
      expect(note, isNot(contains('**c3**')));
      expect(note, contains('+2'));
      expect(note, contains('5 problemas de layout em 5 componentes'));
      final three = buildFuzzNote(manyComponents(3), const FuzzConfig())!;
      expect(three, isNot(contains('+')));
    });

    test('buildFuzzNote cites MX-253 when truncated', () {
      final cut = buildFuzzNote(
        resultOf(const [], truncated: true),
        const FuzzConfig(),
      )!;
      expect(cut, contains('MX-253'));
      final whole = buildFuzzNote(manyComponents(1), const FuzzConfig())!;
      expect(whole, isNot(contains('MX-253')));
      final withFindings = buildFuzzNote(
        resultOf([
          _story('c', 's', [_finding(FuzzKinds.overflow, 'o')]),
        ], truncated: true),
        const FuzzConfig(),
      )!;
      expect(withFindings, contains('MX-253'));
      expect(withFindings, contains('Teste de combinações'));
    });

    test('buildFuzzNote picks the icon from the gate', () {
      final result = manyComponents(1);
      expect(
        buildFuzzNote(result, const FuzzConfig(gate: FuzzGates.block)),
        startsWith('⛔'),
      );
      expect(buildFuzzNote(result, const FuzzConfig()), startsWith('⚠️'));
    });

    test('buildFuzzDetails is null without findings', () {
      expect(buildFuzzDetails(null), isNull);
      expect(buildFuzzDetails(resultOf(const [])), isNull);
    });

    test('buildFuzzDetails renders a table within the budget', () {
      final details = buildFuzzDetails(manyComponents(30))!;
      expect(details.block, CommentBlock.fuzz);
      expect(details.items, 30);
      expect(details.summary, 'Teste de combinações (30 problemas)');
      final full = details.render(1000000);
      expect(
        full,
        startsWith('| Componente | Variação | Problema | Caso | Casos |'),
      );
      expect(full, isNot(contains('more, see them')));
      expect(full.split('\n'), hasLength(32));

      final small = details.render(400);
      expect(small.length, lessThanOrEqualTo(400));
      expect(small, endsWith('veja no Morphix Studio.'));
      final tiny = details.render(10);
      expect(tiny, endsWith('+mais 30; veja no Morphix Studio.'));
    });

    test('a single problem says "problem" in the summary', () {
      expect(
        buildFuzzDetails(manyComponents(1))!.summary,
        'Teste de combinações (1 problema)',
      );
    });

    test('text from the code is escaped into one line', () {
      final result = resultOf([
        _story('btn|x', 'st|ory', [
          _finding(
            FuzzKinds.exception,
            'a | b <script>alert(1)</script> `code` [x](y)\nsecond line',
            location: 'lib/a|b.dart:1',
            example: _case('lab|el', knobs: {'t<ext>': 'va`l\nue'}),
          ),
        ]),
      ]);
      final body = buildFuzzDetails(result)!.render(100000);
      final lines = body.split('\n');
      expect(lines, hasLength(3));
      final row = lines.last;
      expect(row, isNot(contains('<')));
      expect(row, isNot(contains('>')));
      expect(row, isNot(contains('`code`')));
      expect(row, isNot(contains('[x](y)')));
      expect(row, contains(r'a \| b'));
      expect(row, contains('&lt;script&gt;'));
      expect(row, contains(r'\[x\]'));
      expect(row, contains("'code'"));
      expect(row, contains('second line'));
      // Header cells: 5 columns, so 6 unescaped pipes per row.
      expect(RegExp(r'(?<!\\)\|').allMatches(row), hasLength(6));
    });

    test('buildPrComment puts the Knob fuzz block after the explain block', () {
      const ctx = CiContext(
        provider: CiProvider.github,
        event: CiEvent.pullRequest,
        branch: 'feat/a',
        sha: 'headsha1234567',
        baseBranch: 'main',
        baseSha: 'basesha1234567',
        prNumber: '5',
        repoSlug: 'o/r',
        runUrl: 'https://github.com/o/r/actions/runs/1',
      );
      const config = MorphixCiConfig(rootDir: '/r');
      final fuzz = buildFuzzDetails(manyComponents(2))!;
      final md = buildPrComment(
        ctx: ctx,
        config: config,
        head: const [],
        base: const [],
        changes: const {},
        report: null,
        verdict: evaluateGate(
          diff: config.diff,
          summary: null,
          approved: false,
        ),
        links: StudioLinks(siteUrl: '', ctx: ctx, changedIds: const []),
        details: [
          fuzz,
          CommentDetails(
            block: CommentBlock.explain,
            summary: 'Explain (1)',
            items: 1,
            render: (_) => 'explain body',
          ),
        ],
      );
      expect(md,
          contains('<summary>Teste de combinações (2 problemas)</summary>'));
      expect(
        md.indexOf('explain body'),
        lessThan(md.indexOf('Teste de combinações (2 problemas)')),
      );
    });

    test('with gate block the approval line names the fuzz findings', () {
      const ctx = CiContext(
        provider: CiProvider.github,
        event: CiEvent.pullRequest,
        branch: 'feat/a',
        sha: 'headsha1234567',
        baseBranch: 'main',
        baseSha: 'basesha1234567',
        prNumber: '5',
        repoSlug: 'o/r',
      );
      const config = MorphixCiConfig(rootDir: '/r');
      String comment(int blocking) {
        final axes = ReviewAxes(
          fuzz: ReviewAxis(
            enabled: true,
            data: {
              FuzzAxisKeys.blocking: blocking,
              FuzzAxisKeys.findings: 2,
              FuzzAxisKeys.components: 1,
            },
          ),
        );
        return buildPrComment(
          ctx: ctx,
          config: config,
          head: const [],
          base: const [],
          changes: const {},
          report: null,
          verdict: const GateVerdict(GateState.blocked, 'blocked', 'why'),
          links: StudioLinks(siteUrl: '', ctx: ctx, changedIds: const []),
          axes: axes,
        );
      }

      expect(
        comment(2),
        contains(
            'A aprovação também aceita os problemas do teste de propriedades.'),
      );
      expect(comment(0), contains('Para aprovar estas alterações visuais'));
      expect(comment(0), isNot(contains('knob fuzz findings')));
    });
  });

  group('writeFuzzReport', () {
    test('writes morphix-fuzz/fuzz.json', () {
      final dir = Directory.systemTemp.createTempSync('morphix_fuzz_report_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final result = FuzzResult(
        storiesRun: 1,
        stories: [
          _story('button', 'default', [
            _finding(FuzzKinds.overflow, 'overflowed by 1 pixels', cases: 3),
          ]),
        ],
      );
      final file = writeFuzzReport(dir.path, result);
      expect(file.path, '${dir.path}/morphix-fuzz/fuzz.json');
      final json = jsonDecode(file.readAsStringSync()) as Map;
      expect(json['schemaVersion'], 1);
      expect(json['storiesRun'], 1);
      final findings = ((((json['components'] as Map)['button']
          as Map)['stories'] as Map)['default'] as Map)['findings'] as List;
      expect(findings.single, containsPair('cases', 3));
      expect(findings.single, containsPair('kind', 'overflow'));
    });
  });

  group('generated test', () {
    const file = MorphixSourceFile(
      importUri: 'package:ds/light.dart',
      repoPath: 'lib/light.dart',
    );
    const darkFile = MorphixSourceFile(
      importUri: 'package:ds/dark.dart',
      repoPath: 'lib/dark.dart',
    );

    test('without themes the theme is null and the placeholders are gone', () {
      final src = renderKnobFuzzTest(const []);
      expect(src, contains('ThemeData? _theme() => null;'));
      expect(src, contains('build/morphix_fuzz_input.json'));
      expect(src, contains('build/morphix_fuzz_result.json'));
      expect(src, contains('morphixGeneratedComponents'));
      for (final placeholder in [
        '__IMPORTS__',
        '__THEME__',
        '__INPUT__',
        '__RESULT__',
      ]) {
        expect(src, isNot(contains(placeholder)));
      }
    });

    test('uses the unnamed light theme, not the dark one', () {
      final src = renderKnobFuzzTest(const [
        DiscoveredThemeFunction(
          functionName: 'darkTheme',
          file: darkFile,
          dark: true,
        ),
        DiscoveredThemeFunction(functionName: 'lightTheme', file: file),
      ]);
      expect(src, contains("import 'package:ds/light.dart' as t0;"));
      expect(src, contains('ThemeData? _theme() => t0.lightTheme();'));
      expect(src, isNot(contains('ds/dark.dart')));
    });

    test('with only a named brand it uses the brand', () {
      final src = renderKnobFuzzTest(const [
        DiscoveredThemeFunction(
          functionName: 'brandTheme',
          file: file,
          name: 'brand',
        ),
      ]);
      expect(src, contains("import 'package:ds/light.dart' as t0;"));
      expect(src, contains('t0.brandTheme()'));
    });

    test('the hidden pubspec has flutter_test as a dev dependency', () {
      final pubspec = renderHiddenPubspec(
        morphixRoot: '/m',
        packages: const [],
      );
      expect(pubspec, contains('dev_dependencies:'));
      expect(
        pubspec,
        matches(RegExp(r'dev_dependencies:\s+flutter_test:\s+sdk: flutter')),
      );
    });
  });

  group('doctor fuzz check', () {
    MorphixDoctorReport doctorFor(String yaml) {
      final root = Directory.systemTemp.createTempSync('morphix_doctor_fuzz_');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/morphix.yaml').writeAsStringSync(yaml);
      return runMorphixDoctor(rootDir: root);
    }

    MorphixDoctorCheck fuzzCheck(MorphixDoctorReport report) =>
        report.checks.firstWhere((c) => c.id == 'fuzz');

    test('does not appear without the fuzz axis', () {
      final report = doctorFor('title: X\n');
      expect(report.checks.map((c) => c.id), isNot(contains('fuzz')));
      final off = doctorFor('fuzz:\n  enabled: false\n');
      expect(off.checks.map((c) => c.id), isNot(contains('fuzz')));
    });

    test('is ok with the defaults', () {
      final check = fuzzCheck(doctorFor('fuzz:\n  enabled: true\n'));
      expect(check.severity, MorphixCheckSeverity.ok);
    });

    test('warns for scope all', () {
      final check = fuzzCheck(
        doctorFor('fuzz:\n  enabled: true\n  scope: all\n'),
      );
      expect(check.severity, MorphixCheckSeverity.warning);
    });

    test('warns when narrow_width is not below the viewport', () {
      final check = fuzzCheck(
        doctorFor('fuzz:\n  enabled: true\n  narrow_width: 700\n'),
      );
      expect(check.severity, MorphixCheckSeverity.warning);
    });
  });
}
