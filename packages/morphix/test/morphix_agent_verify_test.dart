import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:morphix/src/a11y/a11y_rules.dart';
import 'package:morphix/src/a11y/a11y_runner.dart';
import 'package:morphix/src/agent/agent_verify.dart';
import 'package:morphix/src/ci/ci_config.dart';

A11yStoryResult _story(
  List<A11yNode> nodes, {
  String story = 'Default',
  List<A11yFinding> findings = const [],
}) =>
    A11yStoryResult(
      component: 'ds_button',
      story: story,
      textScale: 1,
      nodes: nodes,
      findings: findings,
    );

const _title = A11yNode(
  label: 'Comprar',
  flags: {'button'},
  left: 10,
  top: 10,
  width: 120,
  height: 48,
);

void main() {
  test('empty inventories do not prove no change', () {
    const empty = A11yResult(stories: []);
    final report = compareVerify(head: empty, base: empty);
    expect(report.status, 'incomplete');
    expect(report.toText(), contains('Nenhuma story'));
  });

  test('unchanged story is ok', () {
    final report = compareVerify(
      base: A11yResult(stories: [
        _story(const [_title])
      ]),
      head: A11yResult(stories: [
        _story(const [_title])
      ]),
      components: const ['ds_button'],
    );
    expect(report.status, 'ok');
    expect(report.toText(), contains('OK'));
  });

  test('layout change is described in text', () {
    const taller = A11yNode(
      label: 'Comprar',
      flags: {'button'},
      left: 10,
      top: 10,
      width: 120,
      height: 80,
    );
    final report = compareVerify(
      base: A11yResult(stories: [
        _story(const [_title])
      ]),
      head: A11yResult(stories: [
        _story(const [taller])
      ]),
      components: const ['ds_button'],
    );
    expect(report.status, 'changed');
    final text = report.toText();
    expect(text, contains('ds_button / Default'));
    expect(text, contains('altura 48 → 80'));
    expect(text, contains('quebra'));
    final json = report.toJson();
    final story = (json['stories'] as List).single as Map;
    expect(story['layoutText'], isNotEmpty);
  });

  test('only findings Base did not have are reported', () {
    const old = A11yFinding(kind: 'missing_label', message: 'old one');
    const fresh = A11yFinding(kind: 'small_target', message: 'new one');
    final report = compareVerify(
      base: A11yResult(stories: [
        _story(const [_title], findings: [old])
      ]),
      head: A11yResult(
        stories: [
          _story(const [_title], findings: [old, fresh]),
        ],
      ),
    );
    expect(report.status, 'problems');
    expect(report.stories.single.newFindings.single.message, 'new one');
  });

  test('story missing in Base is new; no Base means no layout', () {
    final head = A11yResult(stories: [
      _story(const [_title], story: 'Big')
    ]);
    final withBase = compareVerify(
      base: const A11yResult(stories: []),
      head: head,
    );
    expect(withBase.stories.single.isNew, isTrue);
    expect(withBase.status, 'changed');

    final noBase = compareVerify(head: head, comparisonRequested: false);
    expect(noBase.stories.single.layout, isNull);
    expect(noBase.status, 'ok');
  });

  test('missing requested base is incomplete and preserves local findings', () {
    const finding = A11yFinding(kind: 'label', message: 'missing');
    final report = compareVerify(
        head: A11yResult(stories: [
      _story(const [_title], findings: [finding]),
    ]));
    expect(report.status, 'incomplete');
    expect(report.stories.single.newFindings, hasLength(1));
    expect(report.toText(), contains('Acessibilidade (local)'));
  });

  test('base render error makes comparison incomplete', () {
    const error = A11yStoryResult(
        component: 'ds_button',
        story: 'Default',
        textScale: 1,
        nodes: [],
        findings: [],
        error: 'base failed');
    final report = compareVerify(
        base: const A11yResult(stories: [error]),
        head: A11yResult(stories: [
          _story(const [_title])
        ]));
    expect(report.status, 'incomplete');
    expect(report.stories.single.baseError, 'base failed');
  });

  test('partial and complete removals are changes', () {
    final base = A11yResult(stories: [
      _story(const [_title]),
      _story(const [_title], story: 'Big'),
    ]);
    final partial = compareVerify(
        base: base,
        head: A11yResult(stories: [
          _story(const [_title])
        ]));
    expect(partial.status, 'changed');
    expect(partial.stories.where((s) => s.isRemoved).single.story, 'Big');
    final empty =
        compareVerify(base: base, head: const A11yResult(stories: []));
    expect(empty.status, 'changed');
    expect(empty.stories.where((s) => s.isRemoved), hasLength(2));
  });

  test('additional equivalent findings retain multiplicity', () {
    const finding = A11yFinding(kind: 'label', message: 'missing');
    final report = compareVerify(
      base: A11yResult(stories: [
        _story(const [], findings: [finding])
      ]),
      head: A11yResult(stories: [
        _story(const [], findings: [finding, finding])
      ]),
    );
    expect(report.stories.single.newFindings, hasLength(1));
    expect(report.status, 'problems');
  });

  test('render errors are problems', () {
    final report = compareVerify(
      head: const A11yResult(
        stories: [
          A11yStoryResult(
            component: 'x',
            story: 'y',
            textScale: 1,
            nodes: [],
            findings: [],
            error: 'boom',
          ),
        ],
      ),
    );
    expect(report.status, 'incomplete');
    expect(report.toText(), contains('boom'));
  });

  test('runVerify detects a removed component and base capture failure',
      () async {
    final repo = Directory.systemTemp.createTempSync('verify-run-');
    addTearDown(() => repo.deleteSync(recursive: true));
    void git(List<String> args) {
      final result = Process.runSync('git', args, workingDirectory: repo.path);
      expect(result.exitCode, 0, reason: '${result.stderr}');
    }

    Directory('${repo.path}/lib').createSync();
    Directory('${repo.path}/packages/morphix').createSync(recursive: true);
    File('${repo.path}/packages/morphix/pubspec.yaml')
        .writeAsStringSync('name: morphix\n');
    File('${repo.path}/pubspec.yaml').writeAsStringSync('name: example\n');
    final widget = File('${repo.path}/lib/button.dart')
      ..writeAsStringSync(
          '@Morphix()\nclass DsButton extends StatelessWidget {\n'
          'const DsButton({super.key});\n'
          'Widget build(BuildContext context) => const SizedBox();\n}\n');
    git(['init', '-q', '-b', 'main']);
    git(['config', 'user.email', 't@example.com']);
    git(['config', 'user.name', 'T']);
    git(['add', '.']);
    git(['commit', '-q', '-m', 'base']);
    widget.deleteSync();
    final config = MorphixCiConfig.fromYaml('widgets_dirs:\n  - lib\n',
        rootDir: repo.path);
    final report = await runVerify(
        config: config,
        runner: (_, __) async => A11yResult(stories: [
              _story(const [_title])
            ]));
    expect(report.status, 'changed',
        reason: '${report.notes} ${report.tokens?.toJson()}');
    expect(report.stories.single.isRemoved, isTrue);
    final failed = await runVerify(
        config: config,
        runner: (_, __) async => throw StateError('capture failed'));
    expect(failed.status, 'incomplete');
    expect(failed.notes.join(), contains('capture failed'));
  });

  test('usage errors exit 64', () async {
    expect(await runAgentVerifyCommand(['--nope']), 64);
    expect(await runAgentVerifyCommand(['--base']), 64);
  });
}
